#!/bin/zsh
# contact.sh <lang> <out.png>: the ten screenshots of a language on one sheet (for review).
HERE=${0:A:h}; L=$1; OUT=$2
IN=(); for n in 01 02 03 04 05 06 07 08 09 10; do IN+=(-i $HERE/${L}_$n.png); done
ffmpeg -v error -y $IN -filter_complex "[0][1][2][3][4]hstack=5[a];[5][6][7][8][9]hstack=5[b];[a][b]vstack,scale=2400:-1" $OUT
