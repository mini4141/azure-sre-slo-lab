# One image for the service, the worker, the local function runner and the tools.
# Targets: runtime (default) and test (adds pytest, Testcontainers and the tests).
FROM python:3.12.8-slim AS base
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=/srv:/srv/functions PIP_NO_CACHE_DIR=1
WORKDIR /srv
COPY service/requirements.txt service/requirements.txt
RUN pip install -r service/requirements.txt
COPY service/app app
COPY tools tools
COPY slo slo
COPY functions/checks.py functions/local_runner.py functions/
COPY runbooks runbooks

FROM base AS test
COPY service/requirements-dev.txt service/requirements-dev.txt
RUN pip install -r service/requirements-dev.txt
COPY tests tests
COPY pytest.ini .
CMD ["pytest", "-m", "not integration"]

FROM base AS runtime
EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
