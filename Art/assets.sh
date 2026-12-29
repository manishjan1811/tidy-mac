#!/bin/bash
# Emit exactly the viewpoints, stills used by the app.
set -eu
for hub in home clean map protect growth apps files cloud tools activity; do
    echo "$hub.webp"
    case "$hub" in
        home|clean|map|protect|growth|apps|files|cloud)
            for x in {0..8}; do
                for y in {0..6}; do
                    if [[ "$x$y" != 43 ]]; then echo "$hub-p$x$y.webp"; fi
                done
            done ;;
        tools|activity) ;;
    esac
done
