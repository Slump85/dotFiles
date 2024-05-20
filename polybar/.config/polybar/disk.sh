#!/usr/bin/env bash

percent=$(
    df -H / | grep -vE '^Filesystem' | awk '{ print $5}' | tail -1
    )

remaining=$(
    df -H / | grep -vE '^Filesystem' | awk '{ print $4}' | tail -1
    )
echo "$percent • $remaining"
