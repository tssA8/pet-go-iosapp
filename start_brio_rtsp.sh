#!/bin/bash

# Kill existing mediamtx instances
pkill -f mediamtx || true

# Wait a moment
sleep 1

# Start mediamtx with config
/usr/local/bin/mediamtx /Users/petertseng/Documents/snowballv2/mediamtx.yml
