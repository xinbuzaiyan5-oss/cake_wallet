#!/bin/bash

set -x -e

cd "$(dirname "$0")"

HASH=d5f2398fb42d5e5962731bd5f9ea9e6d4d9e19ce

if [[ ! -d "scanqr_c_gozxing/.git" ]];
then
    rm -rf scanqr_c_gozxing
    git clone https://github.com/MrCyjaneK/scanqr_c_gozxing scanqr_c_gozxing
    cd scanqr_c_gozxing
else
    cd scanqr_c_gozxing
    git fetch -a
fi

git reset --hard
git checkout $HASH
git reset --hard

echo "scanqr_c_gozxing source prepared".
