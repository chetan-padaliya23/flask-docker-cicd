FROM python:3.12-alpine
WORKDIR /app
COPY requirements.txt .
RUN pip install --upgrade pip setuptools && pip install -r requirements.txt
COPY app.py .
RUN adduser -D appuser
USER appuser
CMD ["gunicorn", "-b", "0.0.0.0:5000", "app:app"]
