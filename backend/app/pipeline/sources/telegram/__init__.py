from app.pipeline.sources.telegram.fetch import fetch
from app.pipeline.sources.telegram.parse import parse

NAME = "telegram"
DISPLAY_NAME = "Telegram"
USE_PER_ITEM_DEDUP_ONLY = True

__all__ = ["NAME", "DISPLAY_NAME", "USE_PER_ITEM_DEDUP_ONLY", "fetch", "parse"]
