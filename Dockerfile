# 错题训练 · NAS 版
# 镜像里只有标准库，没有第三方依赖，体积约 60MB
FROM python:3.12-alpine

WORKDIR /app

COPY server.py ./
COPY web ./web

ENV PORT=8099 \
    DATA_DIR=/data \
    PYTHONUNBUFFERED=1

# 数据（cuoti.db + photos/）挂在宿主机上，重建容器不丢
VOLUME ["/data"]
EXPOSE 8099

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8099/api/health || exit 1

CMD ["python", "server.py"]
