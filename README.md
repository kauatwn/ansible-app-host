# Automated Linux Host Provisioning & Hardening with Ansible

[![Continuous Integration](https://github.com/kauatwn/ansible-app-host/actions/workflows/ci.yml/badge.svg)](https://github.com/kauatwn/ansible-app-host/actions/workflows/ci.yml)
[![Go Version](https://img.shields.io/badge/Go-1.27-00ADD8?style=flat&logo=go)](https://golang.org/)
[![Ansible](https://img.shields.io/badge/Ansible-IaC-EE0000?style=flat&logo=ansible)](https://www.ansible.com/)
[![Fedora](https://img.shields.io/badge/Fedora-44-51A2DA?style=flat&logo=fedora)](https://fedoraproject.org/)
[![Debian](https://img.shields.io/badge/Debian-13-A81D33?style=flat&logo=debian)](https://www.debian.org/)
[![Caddy](https://img.shields.io/badge/Reverse_Proxy-Caddy-1F88C0?style=flat&logo=caddy)](https://caddyserver.com/)
[![Molecule](https://img.shields.io/badge/Testing-Molecule-6B4FBB?style=flat&logo=ansible)](https://ansible.readthedocs.io/projects/molecule/)

Infraestrutura como Código (**IaC**) para provisionamento, *hardening* e deploy de uma API web em **Go** sobre servidores Linux (**Fedora 44** como plataforma principal e **Debian 13** validado em matriz multi-distro) com **Ansible**, explorando recursos nativos do Sistema Operacional (`systemd`, `firewalld` e **SELinux**) sem depender de *runtime* de containers.

## Visão Geral

Este repositório funciona como um laboratório prático de administração de sistemas Linux (*SysAdmin*), segurança defensiva e automação declarativa.

Em vez de encapsular a aplicação em um container, o playbook configura o host de ponta a ponta: cria um usuário administrativo (`sysadmin`) e um usuário de serviço sem privilégios (`appuser`), executa o binário estático Go via `systemd` restrito a `127.0.0.1:8080` e expõe a aplicação na porta `80` através do proxy reverso **Caddy**.

**Principais componentes:**

- **Ansible:** roles modulares, idempotentes (`changed=0`) e compatíveis com `RedHat` e `Debian`.
- **Segurança & Confinamento:** *drop-in* SSH, `firewalld`, *sandboxing* no `systemd` e políticas **SELinux** (`bin_t` e `httpd_can_network_connect`).
- **Caddy & Go:** proxy reverso para desacoplamento entre a borda HTTP (`:80`) e o binário estático interno (`:8080`).
- **Molecule & GitHub Actions:** testes E2E em containers efêmeros com `systemd` e pipeline de CI.

## Arquitetura

Arquitetura do provisionamento ilustrada abaixo:

![Arquitetura do Provisionamento](docs/architecture.png)

## Decisões Técnicas

### 1. Automação Modular e Multi-Distro

Coordenado por `ansible/playbooks/site.yml`, o provisionamento divide-se em três roles independentes:

- `security`: `firewalld`, *hardening* SSH e criação dos usuários `sysadmin` e `appuser`.
- `app`: deploy do binário Go (`app_binary_src`), contexto SELinux (quando aplicável) e unit `api.service`.
- `proxy`: instalação e configuração do **Caddy** como proxy reverso.

Parâmetros agnósticos ficam em `defaults/main.yml`, enquanto diferenças entre famílias (`sshd` vs. `ssh`, `wheel` vs. `sudo`, pacotes e booleanos SELinux) são carregadas dinamicamente de `vars/RedHat.yml` e `vars/Debian.yml` via `include_vars`.

> [!NOTE]
> **Bootstrap sem Python:** Como imagens minimalistas de cloud frequentemente não trazem o `python3`, o playbook inicia com `gather_facts: false` e instala o interpretador via `ansible.builtin.raw` (`dnf` ou `apt-get`) em `pre_tasks` antes da coleta de fatos.

### 2. Camadas de Segurança

As medidas de segurança aplicadas ao host Linux são resumidas na tabela abaixo:

| Camada | Configuração Aplicada |
| --- | --- |
| **SSH** | *Drop-in* `/etc/ssh/sshd_config.d/00-hardening.conf` bloqueando `root` e autenticação por senha |
| **Firewall (`firewalld`)** | Libera apenas `22/tcp` e `80/tcp` na zona pública |
| **Isolamento de Rede** | Binário Go escuta apenas em `127.0.0.1:8080`, acessível somente pelo Caddy |
| **Sandboxing (`systemd`)** | `appuser` (`/usr/sbin/nologin`) com `NoNewPrivileges=true`, `ProtectSystem=strict`, `ProtectHome=true` e `PrivateTmp=true` |
| **SELinux (`RedHat`)** | Contexto persistente `bin_t` em `/usr/local/bin/api` (`sefcontext` + `restorecon`) e booleano `httpd_can_network_connect` |

### 3. Testes Automatizados (Molecule & CI)

O cenário `ansible/molecule/default/` usa o driver `delegated` com `community.docker` para testar **Fedora 44** (`Dockerfile`) e **Debian 13** (`Dockerfile.debian`) em paralelo.

Os containers iniciam `/usr/sbin/init` (`systemd` como PID 1) com usuário `ansible` (`sudo` sem senha) para validar escalada de privilégios (`become: true`), serviços ativos, *hardening* SSH e requisição E2E `GET http://localhost/`.

> [!WARNING]
> **Trade-off de privilégios nos containers de teste:** Executar o `systemd` como PID 1 e manipular regras de rede (`nftables`) do `firewalld` dentro de um container exige `privileged: true`, `cgroupns_mode: host` e montagem de `/sys/fs/cgroup`. Essas opções são aplicadas **exclusivamente aos containers efêmeros de teste** no `create.yml` e nunca em produção.

## Estrutura do Repositório

A estrutura do projeto é organizada da seguinte forma:

```text
.
├── .github/
│   └── workflows/
│       └── ci.yml                  # Pipeline CI: testes Go, lint, build e Molecule multi-distro
├── cmd/
│   └── api/                        # API HTTP minimalista em Go (slog + graceful shutdown)
├── ansible/
│   ├── ansible.cfg                 # Configurações de SSH, pipelining e execução não-interativa
│   ├── requirements.yml            # Coleções Galaxy (ansible.posix, community.general, community.docker)
│   ├── inventory/
│   │   └── hosts.example.ini       # Modelo de inventário com faixas de documentação RFC 5737
│   ├── playbooks/
│   │   └── site.yml                # Playbook principal (bootstrap Python + orquestração das roles)
│   ├── roles/
│   │   ├── security/               # Firewall, drop-in SSH, appuser e vars/{RedHat,Debian}.yml
│   │   ├── app/                    # Deploy do binário Go, contexto SELinux e unit api.service
│   │   └── proxy/                  # Instalação/configuração do Caddy e vars/{RedHat,Debian}.yml
│   └── molecule/
│       └── default/
│           ├── Dockerfile          # Imagem de teste Fedora 44 com systemd (PID 1)
│           ├── Dockerfile.debian   # Imagem de teste Debian 13 com systemd (PID 1)
│           ├── molecule.yml        # Matriz multi-distro e sequência de 11 etapas
│           ├── create.yml          # Build das imagens e subida dos containers com cgroups v2
│           ├── prepare.yml         # Espera pelo boot completo do systemd
│           ├── converge.yml        # Executa playbooks/site.yml nos containers de teste
│           ├── verify.yml          # Asserções de serviços, hardening SSH e teste HTTP E2E (:80)
│           ├── cleanup.yml         # Limpeza de arquivos temporários
│           └── destroy.yml         # Encerramento gracioso (SIGRTMIN+3) e remoção dos containers
├── go.mod
└── README.md
```

## Como Executar e Validar

### Pré-requisitos

- [Go 1.27+](https://go.dev/dl/)
- [Python 3.15+](https://www.python.org/)
- [Ansible](https://docs.ansible.com/) & [Ansible Molecule](https://docs.ansible.com/projects/molecule/)
- [Docker Engine](https://docs.docker.com/get-docker/) em execução

### 1. Compilar o Binário Estático

Para gerar o binário Go estático (`api`) compatível com Linux, execute:

```bash
mkdir -p bin
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o bin/api ./cmd/api
```

*(Para hosts ARM64, como VMs no Apple Silicon via OrbStack, use `GOARCH=arm64`).*

### 2. Executar a Suíte de Testes (Molecule)

Para validar o playbook e as roles em containers efêmeros com `systemd`, execute:

```bash
cd ansible
molecule test
```

### 3. Provisionar um Servidor Linux (VM / Bare-Metal)

Configure o inventário local (`hosts.ini`) a partir do modelo e execute a sequência de pré-validação antes de aplicar alterações no host:

```bash
cd ansible
cp inventory/hosts.example.ini inventory/hosts.ini
# Edite inventory/hosts.ini informando o IP/hostname e o usuário SSH com sudo do servidor alvo
```

Caso a VM utilize um usuário padrão diferente do configurado no inventário na primeira execução, sobrescreva via `-e "ansible_user=<user>"`.

```bash
ansible-playbook -i inventory/hosts.ini playbooks/site.yml -e "ansible_user=<user>"
```

Após configurar o inventário, execute os comandos abaixo para provisionar o servidor:

```bash
# 1. Instalar as coleções necessárias do Ansible Galaxy
ansible-galaxy collection install -r requirements.yml

# 2. Validar conectividade SSH com o servidor alvo
ansible -i inventory/hosts.ini web -m ansible.builtin.ping

# 3. Simular alterações em modo dry-run antes de aplicar
ansible-playbook -i inventory/hosts.ini playbooks/site.yml --check --diff

# 4. Executar o provisionamento completo
ansible-playbook -i inventory/hosts.ini playbooks/site.yml
```

### 4. Validar o Servidor Pós-Provisionamento

Após a execução do playbook, valide o estado dos serviços, a resposta HTTP pelo proxy reverso e o isolamento da unit:

```bash
# Conferir o status e habilitação no boot dos serviços gerenciados
systemctl status api caddy firewalld

# Validar o fluxo completo através do proxy reverso (porta 80)
curl -i http://<IP_OU_HOSTNAME_DO_SERVIDOR>/

# Auditar as diretivas de sandboxing aplicadas à unit da aplicação
sudo systemd-analyze security api.service
```

As verificações esperadas são resumidas na tabela abaixo:

| Verificação | Resultado Esperado |
| --- | --- |
| **Serviços (`systemctl status`)** | Units `api`, `caddy` e `firewalld` como `active (running)` e `enabled` |
| **Endpoint HTTP (`:80`)** | Status `200 OK` e payload JSON retornado pela API via Caddy |
| **Sandboxing (`systemd-analyze`)** | Diretivas de isolamento ativas (`ProtectSystem=strict`, `NoNewPrivileges`, etc.) |
