#!/bin/sh
# On-demand speed test against Cloudflare's speed endpoints: one stream
# each way, at most 12s per direction (up to ~75 MB of data).
# Prints phase:download, down:<bytes/s>, phase:upload, up:<bytes/s>, phase:
echo phase:download
curl -s -o /dev/null --max-time 12 -w 'down:%{speed_download}\n' 'https://speed.cloudflare.com/__down?bytes=50000000'
echo phase:upload
head -c 25000000 /dev/zero | curl -s -o /dev/null --max-time 12 -w 'up:%{speed_upload}\n' --data-binary @- 'https://speed.cloudflare.com/__up'
echo phase:
