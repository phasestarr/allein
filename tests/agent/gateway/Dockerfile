FROM python:3.13-slim
RUN pip install -q --no-cache-dir aiohttp==3.* google-auth==2.* requests==2.*
COPY gateway.py /app/
USER 1000
CMD ["python", "/app/gateway.py"]
