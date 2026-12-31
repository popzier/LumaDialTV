#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -j 6 -parse-as-library Core/*.swift App/{Design,ChannelStill,Player}.swift Scripts/LiveCheck.swift -o .build/LiveCheck
.build/LiveCheck "$@"
