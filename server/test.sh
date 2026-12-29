#!/bin/sh
# Checks the room rules with the JavaScript that comes with macOS.
cd "$(dirname "$0")"
exec /System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc -m test.js
