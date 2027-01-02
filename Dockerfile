FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# 1. Cài đặt Chromium và các thư viện tối thiểu nhất để giảm dung lượng & RAM
RUN apt-get update && apt-get install -y --no-install-recommends \
    wget unzip ca-certificates \
    chromium-browser \
    libx11-6 libxext6 libxrender1 libxtst6 libxi6 libgtk-3-0 libnss3 libasound2 fonts-noto-color-emoji fonts-liberation \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# 2. Tải Browservice bản chuẩn cho Linux x64
WORKDIR /app
RUN wget -q https://github.com \
    && unzip -q browservice-v0.9.10.0-linux-x64.zip \
    && rm browservice-v0.9.10.0-linux-x64.zip \
    && chmod +x browservice

# Mở cổng 8080 mặc định của Render
EXPOSE 8080

# 3. Khởi chạy với các cờ ép giảm RAM & tối ưu chất lượng ảnh truyền về iPhone 5
CMD ["./browservice", \
     "--vice-opt-http-listen-addr=0.0.0.0:8080", \
     "--vice-opt-quality=70", \
     "--vice-opt-max-window-width=800", \
     "--vice-opt-max-window-height=1400", \
     "--chromium-args=--no-sandbox --disable-dev-shm-usage --disable-gpu --disable-software-rasterizer --disable-extensions --disable-sync --disable-translate --disable-background-networking --no-first-run --renderer-process-limit=1 --js-flags=--max-old-space-size=256"]
