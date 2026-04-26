#!/usr/bin/env bash
# =============================================================================
# performance_benchmark.sh — CPU, disk, memory, and network benchmarks
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "System Performance Benchmark"

REPORT="/tmp/benchmark_$(hostname)_$(date +%Y%m%d_%H%M%S).txt"

{
echo "Performance Benchmark — $(date) — $(hostname)"
echo ""

log_step "CPU: Single-thread (bc compute)"
START=$(date +%s%N)
echo "scale=5000; a(1)*4" | bc -l &>/dev/null
END=$(date +%s%N)
CPU_TIME=$(( (END - START) / 1000000 ))
echo -e "  pi to 5000 digits: ${CPU_TIME}ms"

log_step "CPU: Multi-thread (parallel compressions)"
START=$(date +%s%N)
for i in 1 2 3 4; do (dd if=/dev/urandom bs=10M count=1 2>/dev/null | gzip > /dev/null) & done
wait
END=$(date +%s%N)
PARALLEL_TIME=$(( (END - START) / 1000000 ))
echo -e "  4 parallel gzip 10MB: ${PARALLEL_TIME}ms"

log_step "Disk: Sequential write speed"
DISK_WRITE=$(dd if=/dev/zero of=/tmp/bench_write bs=1M count=512 conv=fdatasync 2>&1 | grep -oP '[0-9.]+ [MG]B/s')
echo "  Sequential write: $DISK_WRITE"
rm -f /tmp/bench_write

log_step "Disk: Sequential read speed"
sync && echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
DISK_READ=$(dd if=/dev/sda bs=1M count=512 2>&1 | grep -oP '[0-9.]+ [MG]B/s' || echo "N/A")
echo "  Sequential read: $DISK_READ"

log_step "Memory: Read bandwidth"
if command -v sysbench &>/dev/null; then
  MEM_RESULT=$(sysbench memory --memory-total-size=4G run 2>/dev/null | grep "transferred" | head -1)
  echo "  $MEM_RESULT"
else
  MEM_RESULT=$(dd if=/dev/zero of=/dev/null bs=1M count=4096 2>&1 | grep -oP '[0-9.]+ [MG]B/s')
  echo "  Memory write (to /dev/null): $MEM_RESULT"
fi

log_step "Network: localhost latency"
PING_RESULT=$(ping -c 20 127.0.0.1 2>/dev/null | tail -2 | head -1)
echo "  $PING_RESULT"

log_step "Network: DNS resolution speed"
START=$(date +%s%N)
for i in 1 2 3 4 5; do host google.com &>/dev/null; done
END=$(date +%s%N)
DNS_TIME=$(( (END - START) / 1000000 / 5 ))
echo "  Avg DNS resolution: ${DNS_TIME}ms"

log_step "Disk IOPS (random 4K)"
if command -v fio &>/dev/null; then
  IOPS=$(fio --name=randread --ioengine=libaio --iodepth=32 --rw=randread \
    --bs=4k --direct=1 --size=256M --numjobs=4 --runtime=10 --group_reporting \
    --filename=/tmp/fio_test 2>/dev/null | grep iops | awk '{print $2}' | head -1)
  echo "  Random 4K read IOPS: $IOPS"
  rm -f /tmp/fio_test
else
  echo "  (install fio for IOPS testing)"
fi

echo ""
echo "Benchmark complete: $(date)"
} | tee "$REPORT"

log_success "Benchmark report: $REPORT"
