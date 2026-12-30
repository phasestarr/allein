# Commands for development and CI. They need Docker, Helm, uv and make. On
# Windows, run them in Git Bash.
export MSYS_NO_PATHCONV := 1

VERSION ?= dev
GOLANGCI := golangci/golangci-lint:v2.16.0@sha256:8e228091f8898f4c47250baee41ec2a45efe3a4e8d34872a3d041b05ce86ff93
KUBECONFORM := ghcr.io/yannh/kubeconform:v0.8.0@sha256:faffaf43f95aa6425306e1ab8d6fcad72acb9049158f38e574c085ea1ec0f64e
ACTIONLINT := rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667

.PHONY: check go chart python files images

check: go chart python files

go: ## Lint and test the Go code
	docker run --rm -v "$(CURDIR):/src" -w /src -v allein-go:/go -v allein-go-build:/root/.cache $(GOLANGCI) \
	  sh -c "golangci-lint run && go test ./..."

chart: ## Render the chart with each file in charts/allein/ci and validate it for the oldest supported Kubernetes
	@set -e; for values in charts/allein/ci/*.yaml; do \
	  echo "$$values"; \
	  helm lint charts/allein --strict --quiet -f $$values; \
	  helm template allein charts/allein -n allein -f $$values \
	    | docker run --rm -i $(KUBECONFORM) -strict -summary -skip HTTPRoute -kubernetes-version 1.29.0; \
	done

python: ## Lint the Python code
	uv tool run ruff@0.17.8 check .
	uv tool run ruff@0.17.8 format --check .

files: ## Lint YAML files and GitHub workflows
	uv tool run yamllint@1.38.0 --strict .
	docker run --rm -v "$(CURDIR):/src:ro" -w /src $(ACTIONLINT)

images: ## Build all images. This also lints the web app.
	docker build -t allein:$(VERSION) --build-arg VERSION=$(VERSION) .
	docker build -t allein-web:$(VERSION) web
	docker build -t allein-sandbox:$(VERSION) sandbox
