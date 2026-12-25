import ComposableArchitecture
import Foundation
import Testing
@testable import NestZone

/// Documents on bills and expenses: none may go missing without a word.
@MainActor
struct MoneyFilesTests {
    private static let bill = MoneyFileParent.bill("b1")

    private func upload(_ name: String) -> MoneyFileUpload {
        MoneyFileUpload(
            file: PhotoUpload(data: Data(name.utf8), contentType: MoneyFileEncoding.pdfType),
            thumbnail: nil,
            name: name
        )
    }

    @Test func oneBatchLandingLeavesTheOthersPlaceholders() async {
        var state = MoneyFilesFeature.State(homeID: "h", parent: Self.bill)
        state.uploading = 3
        let store = TestStore(initialState: state) { MoneyFilesFeature() }
        await store.send(.uploaded(1)) { $0.uploading = 2 }
    }

    @Test func withoutAnIDPicksWait() async {
        let store = TestStore(initialState: MoneyFilesFeature.State(homeID: "h")) {
            MoneyFilesFeature()
        }
        let paper = upload("lease.pdf")
        await store.send(.encodingBegan) { $0.isEncoding = true }
        await store.send(.encoded([paper], tooLarge: 0, unreadable: 0)) {
            $0.isEncoding = false
            $0.pending = [paper]
        }
    }

    @Test func aRefusedUploadSaysSo() async {
        let store = TestStore(
            initialState: MoneyFilesFeature.State(homeID: "h", parent: Self.bill)
        ) {
            MoneyFilesFeature()
        } withDependencies: {
            $0.moneyFiles.add = { _, _, _ in throw AppError.refused(.tooMany) }
        }
        store.exhaustivity = .off
        await store.send(.encoded([upload("a.pdf")], tooLarge: 0, unreadable: 0))
        await store.receive(\.uploadFailed)
        #expect(store.state.uploading == 0)
        #expect(store.state.notice != nil)
    }

    @Test func aBillWaitsForItsDocuments() {
        var state = BillComposerFeature.State(
            homeID: "h", members: [], currency: "USD"
        )
        state.title = "Rent"
        state.amountText = "100"
        #expect(state.canSubmit)
        state.documents.isEncoding = true
        #expect(!state.canSubmit)
        state.documents.isEncoding = false
        state.documents.uploading = 1
        #expect(!state.canSubmit)
    }

    @Test func reportingWaitsForTheViewerToClose() async {
        let file = MoneyFile(id: "f", storageID: "s")
        var state = MoneyFilesFeature.State(homeID: "h", parent: Self.bill)
        state.files = [file]
        state.viewing = file.id
        let store = TestStore(initialState: state) { MoneyFilesFeature() }
        store.exhaustivity = .off
        await store.send(.reportTapped(file.id))
        #expect(store.state.viewing == nil)
        #expect(store.state.report == nil)
        await store.send(.viewerDismissed)
        #expect(store.state.report != nil)
    }
}
