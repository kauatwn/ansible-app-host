#!/usr/bin/env bash
# set +e: não interrompe o diagnóstico se algum comando falhar (ex.: serviço parado)
set +e
# -u: erro se usar variável não definida | pipefail: propaga erro dentro de pipes (|)
set -uo pipefail

diagnose() {
  # local: impede que essas variáveis vazem para fora da função (-a declara um array)
  local container="$1"
  local -a system_units=()

  # Guard clause: pula o container se ele não existir
  # grep: -F (texto literal) -x (linha exata) -q (silencioso, só checa se achou)
  if ! docker ps -a --format '{{.Names}}' | grep -Fxq "$container"; then
    echo "=== [${container}] Container not found, skipping ==="
    return 0
  fi

  # Define as units específicas de cada distribuição (SSH e firewall)
  case "$container" in
    debian-test)
      system_units=(api caddy ssh firewalld)
      ;;
    *)
      system_units=(api caddy sshd firewalld)
      ;;
  esac

  echo "=== [${container}] Systemd Units Status ==="
  docker exec "$container" systemctl status "${system_units[@]}" --no-pager

  echo "=== [${container}] API & Caddy Journal Logs ==="
  docker exec "$container" journalctl -u api -u caddy -n 50 --no-pager
}

echo "=== Running Test Containers ==="
docker ps -a

for container in fedora-test debian-test; do
  diagnose "$container"
done