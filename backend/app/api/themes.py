from pathlib import Path
from typing import Any, Dict, List
from fastapi import APIRouter

router = APIRouter(prefix="/themes", tags=["App Themes"])

_THEMES_STATIC_DIR = Path(__file__).resolve().parents[2] / "static" / "themes"

_THEME_CATALOG: List[Dict[str, Any]] = [
    {
        "id": "classic",
        "name": "JobMatch",
        "name_kh": "លំនាំដើម",
        "category": "classic",
        "built_in": True,
        "is_dark_theme": False,
        "accent_hex": "#0072FF",
        "accent_deep_hex": "#063BB0",
        "accent_light_hex": "#3B82F6",
        "surface_tint_hex": "#F4F7FB",
        "gradient_hexes": ["#063BB0", "#0072FF", "#38BDF8"],
        "wallpaper_file": None,
    },
    {
        "id": "khmer_heritage",
        "name": "Khmer Heritage",
        "name_kh": "មរតកខ្មែរ",
        "category": "cultural",
        "built_in": False,
        "is_dark_theme": False,
        "accent_hex": "#B45309",
        "accent_deep_hex": "#78350F",
        "accent_light_hex": "#D97706",
        "surface_tint_hex": "#FBF6EE",
        "gradient_hexes": ["#3E2723", "#B45309", "#E8C58E"],
        "wallpaper_file": "khmer_heritage.jpg",
    },
    {
        "id": "bon_om_touk",
        "name": "Bon Om Touk",
        "name_kh": "បុណ្យអុំទូក",
        "category": "festival",
        "built_in": False,
        "is_dark_theme": False,
        "accent_hex": "#0284C7",
        "accent_deep_hex": "#0C4A6E",
        "accent_light_hex": "#38BDF8",
        "surface_tint_hex": "#EFF7FD",
        "gradient_hexes": ["#0C4A6E", "#0284C7", "#38BDF8"],
        "wallpaper_file": "bon_om_touk.jpg",
    },
    {
        "id": "pchum_ben",
        "name": "Pchum Ben",
        "name_kh": "ភ្ជុំបិណ្ឌ",
        "category": "festival",
        "built_in": False,
        "is_dark_theme": False,
        "accent_hex": "#9F1239",
        "accent_deep_hex": "#4C0519",
        "accent_light_hex": "#E11D48",
        "surface_tint_hex": "#FDF4F5",
        "gradient_hexes": ["#4C0519", "#9F1239", "#D97706"],
        "wallpaper_file": "pchum_ben.jpg",
    },
    {
        "id": "golden_land",
        "name": "Golden Land",
        "name_kh": "ដែនដីមាស",
        "category": "cultural",
        "built_in": False,
        "is_dark_theme": True,
        "accent_hex": "#D97706",
        "accent_deep_hex": "#78350F",
        "accent_light_hex": "#FBBF24",
        "surface_tint_hex": "#16120D",
        "gradient_hexes": ["#1C150C", "#78350F", "#F59E0B"],
        "wallpaper_file": "golden_land.jpg",
    },
    {
        "id": "khmer_new_year",
        "name": "Khmer New Year",
        "name_kh": "ចូលឆ្នាំខ្មែរ",
        "category": "festival",
        "built_in": False,
        "is_dark_theme": False,
        "accent_hex": "#DC2626",
        "accent_deep_hex": "#7F1D1D",
        "accent_light_hex": "#F59E0B",
        "surface_tint_hex": "#FFF7ED",
        "gradient_hexes": ["#991B1B", "#DC2626", "#F59E0B"],
        "wallpaper_file": "khmer_new_year.jpg",
    },
    {
        "id": "retro",
        "name": "Retro",
        "name_kh": "រ៉េត្រូ",
        "category": "lifestyle",
        "built_in": False,
        "is_dark_theme": False,
        "accent_hex": "#C2410C",
        "accent_deep_hex": "#7C2D12",
        "accent_light_hex": "#EA580C",
        "surface_tint_hex": "#FAF5EE",
        "gradient_hexes": ["#115E59", "#C2410C", "#F5CBA7"],
        "wallpaper_file": "retro.jpg",
    },
    {
        "id": "dots",
        "name": "Dots",
        "name_kh": "មីនីម៉ល",
        "category": "lifestyle",
        "built_in": True,
        "is_dark_theme": False,
        "accent_hex": "#E11D48",
        "accent_deep_hex": "#9F1239",
        "accent_light_hex": "#FB7185",
        "surface_tint_hex": "#F8F9FB",
        "gradient_hexes": ["#9F1239", "#E11D48", "#FB7185"],
        "wallpaper_file": None,
    },
]


@router.get("")
def list_themes() -> Dict[str, Any]:
    """EP-46: Return catalog of built-in and downloadable cultural app themes."""
    items: List[Dict[str, Any]] = []
    for entry in _THEME_CATALOG:
        filename = entry.get("wallpaper_file")
        wallpaper_url = f"/static/themes/{filename}" if filename else None
        size_kb = 0
        if filename:
            fp = _THEMES_STATIC_DIR / filename
            if fp.is_file():
                size_kb = max(1, fp.stat().st_size // 1024)
        items.append(
            {
                "id": entry["id"],
                "name": entry["name"],
                "name_kh": entry["name_kh"],
                "category": entry["category"],
                "built_in": entry["built_in"],
                "is_dark_theme": entry["is_dark_theme"],
                "accent_hex": entry["accent_hex"],
                "accent_deep_hex": entry["accent_deep_hex"],
                "accent_light_hex": entry["accent_light_hex"],
                "surface_tint_hex": entry["surface_tint_hex"],
                "gradient_hexes": entry["gradient_hexes"],
                "wallpaper_url": wallpaper_url,
                "size_kb": size_kb,
            }
        )
    return {"themes": items}
