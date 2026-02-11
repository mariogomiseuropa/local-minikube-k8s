# =============================================================================
# Data Platform on Minikube — Makefile
# Stack: ArgoCD + Airbyte + Dagster
# =============================================================================

.PHONY: help minikube-start minikube-stop minikube-delete fix-arm64 \
        argocd-install argocd-password argocd-ui \
        airbyte-install airbyte-ui \
        dagster-install dagster-ui \
        all status

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-25s\033[0m %s\n", $$1, $$2}'

# =============================================================================
# Minikube
# =============================================================================

minikube-start: ## Start Minikube cluster
	minikube start --driver=docker --cpus=6 --memory=10240 --disk-size=60g --kubernetes-version=stable

minikube-stop: ## Stop Minikube cluster
	minikube stop

minikube-delete: ## Delete Minikube cluster
	minikube delete

minikube-status: ## Show Minikube status
	minikube status

fix-arm64: ## Fix amd64 emulation on Apple Silicon (required for Dagster)
	docker run --rm --privileged tonistiigi/binfmt --install amd64
	minikube ssh -- "docker run --rm --privileged tonistiigi/binfmt --install amd64"
	@echo "✅ QEMU amd64 emulation enabled"

# =============================================================================
# ArgoCD
# =============================================================================

argocd-install: ## Install ArgoCD on Minikube
	kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml --server-side=true --force-conflicts
	@echo "Waiting for ArgoCD pods to be ready..."
	kubectl wait --for=condition=available deployment/argocd-server -n argocd --timeout=300s
	@echo "✅ ArgoCD installed successfully"

argocd-password: ## Get ArgoCD admin password
	@echo "Username: admin"
	@echo "Password: $$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"

argocd-ui: ## Open ArgoCD UI (port-forward on 8080)
	@echo "ArgoCD UI available at https://localhost:8080"
	kubectl port-forward svc/argocd-server -n argocd 8080:443

# =============================================================================
# Airbyte
# =============================================================================

airbyte-install: ## Install Airbyte via Helm
	kubectl create namespace airbyte --dry-run=client -o yaml | kubectl apply -f -
	helm repo add airbyte https://airbytehq.github.io/helm-charts
	helm repo update
	helm upgrade --install airbyte airbyte/airbyte -n airbyte \
		-f airbyte/base/values.yaml \
		--timeout 10m --wait
	@echo "✅ Airbyte installed successfully"

airbyte-ui: ## Open Airbyte UI (port-forward on 8000)
	@echo "Airbyte UI available at http://localhost:8000"
	kubectl port-forward svc/airbyte-airbyte-server-svc -n airbyte 8000:8001

# =============================================================================
# Dagster
# =============================================================================

dagster-install: ## Install Dagster via Helm
	kubectl create namespace dagster --dry-run=client -o yaml | kubectl apply -f -
	helm repo add dagster https://dagster-io.github.io/helm
	helm repo update
	helm upgrade --install dagster dagster/dagster -n dagster \
		-f dagster/base/values.yaml \
		--timeout 10m --wait
	@echo "✅ Dagster installed successfully"

dagster-ui: ## Open Dagster UI (port-forward on 3000)
	@echo "Dagster UI available at http://localhost:3000"
	kubectl port-forward svc/dagster-dagster-webserver -n dagster 3000:80

# =============================================================================
# All-in-one
# =============================================================================

all: argocd-install airbyte-install dagster-install ## Install entire stack
	@echo "✅ Full data platform deployed"

status: ## Show status of all components
	@echo "=== Minikube ==="
	@minikube status || true
	@echo ""
	@echo "=== ArgoCD ==="
	@kubectl get pods -n argocd --no-headers 2>/dev/null || echo "Not installed"
	@echo ""
	@echo "=== Airbyte ==="
	@kubectl get pods -n airbyte --no-headers 2>/dev/null || echo "Not installed"
	@echo ""
	@echo "=== Dagster ==="
	@kubectl get pods -n dagster --no-headers 2>/dev/null || echo "Not installed"
