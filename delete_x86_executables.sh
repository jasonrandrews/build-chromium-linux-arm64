#!/bin/bash

LOG_PATH="${X86_PURGE_LOG:-/tmp/deleted_x86_bins.txt}"

# Truncate or create the log file
: > "$LOG_PATH" 2>/dev/null || true

find . -type f -executable -exec file {} \; | \
  grep -E "ELF.*(x86-64|80386)" | \
  cut -d: -f1 | \
  while read -r file; do
    echo "Deleting: $file"
    echo "$file" >> "$LOG_PATH" 2>/dev/null || true
    rm -f "$file"
  done

echo "Done removing x86/x86_64 executables"
if [ -f "$LOG_PATH" ]; then
  echo "Deleted paths logged to: $LOG_PATH"
fi
