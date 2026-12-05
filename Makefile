CHARTS := $(sort $(dir $(wildcard charts/*/Chart.yaml)))

.PHONY: help lint template
help:
	@printf '%s\n' 'make lint      Lint all charts' 'make template   Render all charts with example values'

lint:
	@set -e; for chart in $(CHARTS); do helm lint "$$chart"; done

template:
	@set -e; for chart in $(CHARTS); do helm template rivergate "$$chart" --namespace rivergate >/dev/null; done
