from app.pipeline.sources.bongthom.fetch import fetch
from app.pipeline.sources.bongthom.parse import parse

NAME = "bongthom"
DISPLAY_NAME = "BongThom"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
