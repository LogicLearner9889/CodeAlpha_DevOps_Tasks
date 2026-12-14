.PHONY: help up down restart build logs ps health monitor troubleshoot test clean

help:
	@echo "Targets: up down restart build logs ps health monitor troubleshoot test clean"

up:
	./scripts/deploy.sh

down:
	docker compose down

restart:
	docker compose restart

build:
	docker compose build --no-cache

logs:
	docker compose logs -f --tail=100

ps:
	docker compose ps

health:
	./scripts/monitor.sh 0 --once

monitor:
	./scripts/monitor.sh 10

troubleshoot:
	./scripts/troubleshoot.sh

test:
	python -m pytest -q tests

clean:
	docker compose down --volumes --rmi local --remove-orphans
