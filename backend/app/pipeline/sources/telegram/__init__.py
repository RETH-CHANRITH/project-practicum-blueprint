from app.pipeline.sources.telegram.fetch import fetch
from app.pipeline.sources.telegram.parse import parse

NAME = "telegram"
DISPLAY_NAME = "Telegram"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
