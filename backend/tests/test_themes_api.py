from fastapi.testclient import TestClient

from main import app


def test_list_downloadable_themes_and_static_assets():
    client = TestClient(app)
    resp = client.get("/api/v1/themes")
    assert resp.status_code == 200, resp.text
    payload = resp.json()
    themes = payload["themes"]
    assert len(themes) >= 8

    ids = {t["id"] for t in themes}
    for required in (
        "classic",
        "khmer_heritage",
        "bon_om_touk",
        "pchum_ben",
        "golden_land",
        "khmer_new_year",
        "retro",
        "dots",
    ):
        assert required in ids

    for theme in themes:
        if not theme["built_in"]:
            assert theme["wallpaper_url"].startswith("/static/themes/")
            assert theme["size_kb"] > 0
            asset_resp = client.get(theme["wallpaper_url"])
            assert asset_resp.status_code == 200
            assert len(asset_resp.content) > 10_000
