import Foundation

/// What the browser reads off the page it is showing.
public struct RecipePageSnapshot: Equatable, Sendable {
    var url: String
    var title: String
    /// JSON-LD blocks, and the page's microdata turned into one more.
    var scripts: [String]
    /// The visible text of the main part of the page.
    var text: String
    var siteName: String?
    var image: URL?

    /// The script that reads a page. It returns one JSON string, so a page
    /// that fails halfway costs nothing: whatever it found comes back.
    static let script = """
    (function () {
      function clean(s) { return (s || '').replace(/\\s+/g, ' ').trim(); }
      function meta(p) {
        var m = document.querySelector('meta[property="' + p + '"], meta[name="' + p + '"]');
        return m ? m.content : null;
      }
      var out = { url: location.href, title: document.title, scripts: [], text: '', siteName: meta('og:site_name'), image: meta('og:image') };
      try {
        document.querySelectorAll('script[type="application/ld+json"]').forEach(function (s) { out.scripts.push(s.textContent); });
      } catch (e) {}
      try {
        var root = document.querySelector('[itemtype*="schema.org/Recipe"]');
        if (root) {
          var all = function (name) { return Array.prototype.slice.call(root.querySelectorAll('[itemprop="' + name + '"]')); };
          var val = function (n) { return n.getAttribute('content') || n.getAttribute('datetime') || n.getAttribute('src') || clean(n.textContent); };
          var r = { '@type': 'Recipe' };
          var name = all('name')[0]; if (name) r.name = val(name);
          r.recipeIngredient = all('recipeIngredient').concat(all('ingredients')).map(val);
          r.recipeInstructions = all('recipeInstructions').map(function (n) {
            var items = n.querySelectorAll('li, p');
            return items.length > 1 ? Array.prototype.map.call(items, function (i) { return clean(i.textContent); }) : clean(n.textContent);
          });
          ['recipeYield', 'prepTime', 'cookTime', 'totalTime', 'description', 'image'].forEach(function (p) {
            var n = all(p)[0]; if (n) r[p] = val(n);
          });
          out.scripts.push(JSON.stringify(r));
        }
      } catch (e) {}
      try {
        var main = document.querySelector('main') || document.querySelector('article') || document.body;
        out.text = ((main && main.innerText) || '').replace(/\\n{3,}/g, '\\n\\n').slice(0, 60000);
      } catch (e) {}
      return JSON.stringify(out);
    })()
    """

    init(url: String, title: String, scripts: [String], text: String, siteName: String?, image: URL?) {
        self.url = url
        self.title = title
        self.scripts = scripts
        self.text = text
        self.siteName = siteName
        self.image = image
    }

    /// Decodes what `script` returned.
    init?(json: Any?) {
        guard let string = json as? String,
              let data = string.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let url = object["url"] as? String else { return nil }
        self.init(
            url: url,
            title: (object["title"] as? String) ?? "",
            scripts: (object["scripts"] as? [String]) ?? [],
            text: (object["text"] as? String) ?? "",
            siteName: (object["siteName"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            image: (object["image"] as? String).flatMap { URL(string: $0) }
                .flatMap { $0.scheme?.lowercased() == "https" && $0.host() != nil ? $0 : nil }
        )
    }
}

/// Turns a page into a recipe draft, cheapest and most exact first: the
/// structured data the page publishes, then Apple's language model on the
/// page's text, and — the caller's last resort — the server.
enum RecipePageReader {
    /// A draft from the page's own structured data, or nil.
    static func structured(_ page: RecipePageSnapshot, siteName: String?) -> RecipeDraft? {
        var draft = RecipeJSONLD.recipe(
            fromScripts: page.scripts, pageURL: page.url, siteName: siteName ?? page.siteName
        )
        if draft?.imageURL == nil { draft?.imageURL = page.image }
        return draft
    }

    /// A draft read by the language model, or nil when there is none on this
    /// phone (Apple Intelligence off, an unsupported device or language), the
    /// page is not one recipe, or the model refused.
    static func generated(_ page: RecipePageSnapshot, siteName: String?) async throws -> RecipeDraft? {
        guard #available(iOS 26.0, *) else { return nil }
        let text = page.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > 200 else { return nil }
        guard let draft = try await RecipeLanguageModel.read(
            text: text, pageURL: page.url, siteName: siteName ?? page.siteName
        ) else { return nil }
        var result = draft
        result.imageURL = page.image
        return result
    }

    /// The part of a long page worth reading: a little before the first
    /// "ingredients", cut to what the model can hold.
    static func focus(_ text: String, limit: Int) -> String {
        let lower = text.lowercased()
        var start = text.startIndex
        for marker in ["ingredient", "malzeme", "ingrediens"] {
            if let hit = lower.range(of: marker) {
                let offset = lower.distance(from: lower.startIndex, to: hit.lowerBound)
                start = text.index(text.startIndex, offsetBy: max(offset - 400, 0))
                break
            }
        }
        return String(text[start...].prefix(limit))
    }
}
