# Rule tests with the files baked in, so a Jenkins container needs no host bind mount.
FROM prom/prometheus:v3.1.0
WORKDIR /w
COPY observability observability
ENTRYPOINT ["sh", "-c", "promtool check rules observability/rules/slo-rules.yml && promtool test rules observability/rules/tests/slo-rules.test.yml"]
