# 演習3：アプリのコンテナのイメージを作るためのひな形（app/Dockerfile に置きます）
FROM public.ecr.aws/docker/library/python:3.12-slim

# root ではない利用者で動かす
RUN useradd --create-home appuser
WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt gunicorn==23.0.0

COPY . .
USER appuser

ENV PORT=8080
EXPOSE 8080
# app.py の中の Flask のアプリ（変数名 app）を動かす
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "app:app"]
