FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && \
    useradd --system --uid 10001 --home-dir /app yugram && \
    install -d -o yugram -g yugram -m 0700 /data
COPY --chmod=644 server.py bot.py ./
ENV DB_PATH=/data/yugram.sqlite3 PORT=8080
EXPOSE 8080
CMD ["python", "-u", "server.py"]
