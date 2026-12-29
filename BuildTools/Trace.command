#!/bin/zsh -f
set -o pipefail
umask 077
cd -- "${0:A:h}/../Helpers" || exit 1
echo "Tidy • Optional macOS diagnostic"
echo "Apple eslogger needs administrator authentication and Terminal Full Disk Access."
echo "The OS stream includes system-wide creation, rename and close events."
echo "A local, unprivileged reader discards unrelated events and saves only matching process metadata."
echo "Control-C stops capture. No daemon is installed."
/usr/bin/sudo /usr/bin/eslogger create rename close | ./TidyEvents
