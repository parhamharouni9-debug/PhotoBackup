# سرور ساده‌ی بکاپ عکس با FastAPI
# اجرا: uvicorn server:app --host 0.0.0.0 --port 8000

import os
import re

from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.responses import JSONResponse

# 🔧 کلید API را با مقدار اپ خودتان جایگزین کنید
API_KEY = "YOUR-API-KEY"

# پوشه‌ی ذخیره‌ی فایل‌ها
UPLOAD_DIR = "uploads"
os.makedirs(UPLOAD_DIR, exist_ok=True)

app = FastAPI(title="PhotoBackup Server")


# نگاشت Content-Type به پسوند فایل
def extension_for(content_type: str | None) -> str:
    """پسوند فایل را بر اساس Content-Type تعیین می‌کند (پیش‌فرض .jpg)"""
    if not content_type:
        return ".jpg"
    ct = content_type.split(";")[0].strip().lower()
    if ct in ("image/jpeg", "image/jpg", "application/jpeg"):
        return ".jpg"
    if ct == "image/png":
        return ".png"
    if ct in ("image/heic", "image/heif"):
        return ".heic"
    return ".jpg"


def safe_name(asset_id: str) -> str:
    """نام امن برای فایل: کاراکترهای غیرمجاز با _ جایگزین و حداکثر ۸۰ کاراکتر"""
    name = re.sub(r"[^A-Za-z0-9._-]", "_", asset_id)
    name = name.lstrip(".") or "asset"
    if len(name) > 80:
        name = name[:80]
    return name


@app.post("/upload")
async def upload(
    request: Request,
    x_api_key: str | None = Header(default=None, alias="X-API-Key"),
    x_asset_id: str | None = Header(default=None, alias="X-Asset-Id"),
):
    # بررسی کلید API (۴۰۱ برای کلید اشتباه)
    if x_api_key != API_KEY:
        raise HTTPException(status_code=401, detail="invalid api key")

    if not x_asset_id:
        raise HTTPException(status_code=400, detail="missing X-Asset-Id")

    # هر خطای غیرمنتظره‌ای به‌جای 500 به JSON با status 200 تبدیل می‌شود
    try:
        # خواندن بدنه‌ی درخواست
        data = await request.body()

        # پسوند بر اساس Content-Type
        ext = extension_for(request.headers.get("content-type"))
        base = safe_name(x_asset_id)

        # اگر پسوند امن از قبل داخل نام هست، دوباره اضافه نکن
        lower = base.lower()
        if lower.endswith((".jpg", ".jpeg", ".png", ".heic", ".heif")):
            filename = base
        else:
            filename = base + ext

        path = os.path.join(UPLOAD_DIR, filename)

        # اگر فایل از قبل هست و همان حجم را دارد، رد کن
        if os.path.exists(path) and os.path.getsize(path) == len(data):
            return {"ok": True, "size": len(data), "skipped": True}

        # ذخیره‌ی فایل (نوشتن اتمیک)
        tmp = path + ".part"
        with open(tmp, "wb") as f:
            f.write(data)
        os.replace(tmp, path)

        # خروجی موفق
        return {"ok": True, "size": len(data), "file": filename}

    except Exception as e:  # noqa: BLE001
        return JSONResponse(status_code=200, content={"ok": False, "err": str(e)})
