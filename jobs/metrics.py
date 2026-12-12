"""Prometheus metrics for the streaming driver, fed by a StreamingQueryListener."""
from prometheus_client import Counter, Gauge, start_http_server
from pyspark.sql.streaming import StreamingQueryListener

ROWS = Counter("lakehouse_stream_input_rows_total", "Rows read from Kafka by the streaming job")
BATCHES = Counter("lakehouse_stream_batches_total", "Micro-batches completed")
BATCH_SECONDS = Gauge("lakehouse_stream_batch_duration_seconds", "Duration of the last micro-batch")
LAG = Gauge("lakehouse_stream_offset_lag", "Latest topic offsets minus processed offsets, summed over partitions")


class Listener(StreamingQueryListener):
    def __init__(self):
        super().__init__()
        self.last_rows_at = None
        self.last_progress = None

    def onQueryStarted(self, event):
        pass

    def onQueryIdle(self, event):
        pass

    def onQueryTerminated(self, event):
        pass

    def onQueryProgress(self, event):
        import time
        p = event.progress
        rows = p.numInputRows or 0
        ROWS.inc(rows)
        BATCHES.inc()
        BATCH_SECONDS.set((p.batchDuration or 0) / 1000.0)
        if rows:
            self.last_rows_at = time.time()
        for src in p.sources:
            end, latest = _offsets(src.endOffset), _offsets(src.latestOffset)
            if end is not None and latest is not None:
                LAG.set(max(latest - end, 0))
        self.last_progress = p.json


def _offsets(raw):
    """Sum of partition offsets from {"orders": {"0": 12, "1": 7}}."""
    import json
    if not raw:
        return None
    try:
        return sum(sum(parts.values()) for parts in json.loads(raw).values())
    except (ValueError, AttributeError):
        return None


def serve(port=8000):
    start_http_server(port)
