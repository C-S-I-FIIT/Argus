# Argus ELK agentic based monitoring

Argus is a Docker Compose-based Elastic Stack SIEM system designed for centralized security monitoring of Windows. It deploys Elasticsearch, Kibana, and Fleet Server with auto-generated SSL certificates and declarative Fleet agent policies.

> **Whole repository is build on top of existing ELK setup**, available at [https://github.com/evermight/elastic-stack-docker-part-two](https://github.com/evermight/elastic-stack-docker-part-two). 


## Table of Contents

- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Environment Variables](#environment-variables)
  - [Root .env](#root-env)
  - [Fleet Server .env](#fleet-server-env)
  - [Agent Extension .env](#agent-extension-env)
- [Fleet Agent Policies](#fleet-agent-policies)
- [Enrolling Endpoints](#enrolling-endpoints)
  - [Windows (Basic)](#windows-basic)
- [Creating New Agent Extensions](#creating-new-agent-extensions)
- [SSL Certificates](#ssl-certificates)
- [Useful Commands](#useful-commands)

## Prerequisites

- Docker Engine 
- Access to docker.elastic.co to download repositories 

## Quick Start

**Option A** - Automated setup using `init.sh`:

```bash
./init.sh
```

This creates the required Docker volume and network, builds and starts the core stack (Elasticsearch, Kibana), waits for Kibana to become healthy, then deploys Fleet Server automatically.

**Option B** - Manual setup:

```bash
# 1. Create external Docker resources
docker volume create certs
docker network create siem-ng

# 2. Start the core stack
docker-compose up --build -d

# 3. Wait for Kibana to be healthy, then deploy Fleet Server
cd extensions/fleet
docker-compose up --build -d
```

**Tear down** (removes all data):

```bash
docker-compose down --remove-orphans --volumes
cd extensions/fleet && docker-compose down --volumes
```


### Key Files

| File | Purpose |
|------|---------|
| `docker-compose.yml` | Core stack orchestration (setup, es01, kibana, logstash) |
| `.env` | Root environment variables for the core stack |
| `setup/entrypoint.sh` | Certificate generation and Elasticsearch bootstrap |
| `kibana/config/kibana.yml` | Fleet outputs, packages, agent policies, encryption keys |
| `extensions/fleet/docker-compose.yml` | Fleet Server deployment |
| `extensions/fleet/.env` | Fleet Server environment configuration |
| `extensions/base_agent_template/` | Template for creating new agent extensions |

## Environment Variables

### Root `.env`

The root `.env` file configures the entire core stack. Copy the defaults and change values before first run.

| Variable | Description | Default |
|----------|-------------|---------|
| `ELASTIC_PASSWORD` | Password for the `elastic` superuser | `changeme` |
| `ELASTIC_USERNAME` | Elasticsearch username | `elastic` |
| `ELASTIC_SERVER` | Elasticsearch URL (internal) | `https://es01` |
| `ELASTIC_PORT` | Elasticsearch port | `9200` |
| `KIBANA_PASSWORD` | Password for `kibana_system` user | `changeme` |
| `KIBANA_SERVER` | Kibana URL (internal) | `https://kibana` |
| `KIBANA_PORT` | Kibana exposed port | `5601` |
| `FLEET_SERVER` | Fleet Server URL (internal) | `https://fleet-server` |
| `FLEET_SERVER_PORT` | Fleet Server port | `8220` |
| `ELK_PRODUCTION_IP` | Production IP added to certificate | `127.0.0.1` |
| `ELK_PRODUCTION_DOMAIN` | Production domain added to certificate | `localhost` |
| `STACK_VERSION` | Elastic Stack version for all images | `9.1.3` |
| `CLUSTER_NAME` | Elasticsearch cluster name | `argus_monitoring` |
| `LICENSE` | Elasticsearch license type | `basic` |
| `ES_MEM_LIMIT` | Elasticsearch memory limit (bytes) | `3073741824` (~3 GB) |
| `KB_MEM_LIMIT` | Kibana memory limit (bytes) | `1073741824` (~1 GB) |
| `LS_MEM_LIMIT` | Logstash memory limit (bytes) | `1073741824` (~1 GB) |
| `SAVED_OBJECT_ENCRYPTION_KEY` | Kibana saved objects encryption key | *(generate before use)* |
| `REPORTING_ENCRYPTIONKEY` | Kibana reporting encryption key | *(generate before use)* |
| `SECURITY_ENCRYPTIONKEY` | Kibana security encryption key | *(generate before use)* |

> **Important:** Generate unique encryption keys before production deployment:
> ```bash
> docker exec -it kibana bin/kibana-encryption-keys generate
> ```

### Fleet Server `.env`

Located at `extensions/fleet/.env`. Controls Fleet Server enrollment and certificate configuration.

**Safe to modify:**

| Variable | Description | Default |
|----------|-------------|---------|
| `KIBANA_FLEET_USERNAME` | Username for Fleet-Kibana communication | `elastic` |
| `KIBANA_FLEET_PASSWORD` | Password for Fleet-Kibana communication | `changeme` |
| `KIBANA_HOST` | Kibana URL for Fleet setup | `https://kibana:5601` |

**Modify with caution:**

| Variable | Description | Default |
|----------|-------------|---------|
| `FLEET_INSECURE` | Accept self-signed certificates | `true` |
| `FLEET_SERVER_PORT` | Fleet Server listening port | `8220` |
| `FLEET_SERVER_POLICY_ID` | Policy ID to enroll with | `fleet_server_policy_argus` |
| `STACK_VERSION` | Must match the root `STACK_VERSION` | `9.1.3` |
| `FLEET_SERVER_ELASTICSEARCH_HOST` | Elasticsearch URL for Fleet | `https://es01:9200` |
| `FLEET_URL` | Fleet Server URL | `https://fleet-server:8220` |

Certificate-related variables (`FLEET_SERVER_CERT`, `FLEET_CA`, `SSL_CERTIFICATE_AUTHORITIES`, etc.) reference the shared `certs` volume. Do not change these unless you bring your own certificates.

### Agent Extension `.env`

Located at `extensions/base_agent_template/.env.example`. Copy to `.env` and fill in values when creating a new agent extension.

| Variable | Description | Example |
|----------|-------------|---------|
| `STACK_VERSION` | Must match the root `STACK_VERSION` | `9.1.3` |
| `FLEET_ENROLLMENT_TOKEN` | Enrollment token from Kibana Fleet UI | *(from Fleet UI)* |
| `FLEET_SERVER_URL` | Fleet Server address reachable by the agent | `https://fleet-server` |
| `FLEET_SERVER_PORT` | Fleet Server port | `8220` |

## Fleet Agent Policies

Policies are declared in `kibana/config/kibana.yml` and provisioned automatically on Kibana startup:
Argus
| Policy | ID | Integrations | Purpose |
|--------|----|-------------|---------|
| `Fleet_Server_Policy_Argus` | `fleet_server_policy_Argus` | fleet_server, elastic_agent | Fleet Server management |
| `Windows_Argus_Policy` | `windows_policy_Argus` | windows, system | Windows event logs + system metrics |

Enrollment tokens for each policy are generated automatically and can be found in the Kibana Fleet UI under **Fleet > Settings > Enrollment tokens**, or retrieved via API:

```bash
curl -k -u elastic:$ELASTIC_PASSWORD \
  https://localhost:5601/api/fleet/enrollment_api_keys \
  -H "kbn-xsrf: true"
```

## Enrolling Endpoints

### Windows (Basic)

`extensions/agents/windows/agentInstall.ps1` provides a minimal install script:

1. Edit the script and set your Fleet Server URL and enrollment token.
2. Run as Administrator:

```powershell
.\agentInstall.ps1
```

## Creating New Agent Extensions

Use `extensions/base_agent_template/` as a starting point for deploying additional agents (e.g., threat intelligence integrations):

```bash
# 1. Copy the template
cp -r extensions/base_agent_template extensions/my-agent

# 2. Configure
cd extensions/my-agent
cp .env.example .env
# Edit .env and set:
#   STACK_VERSION          - must match root .env
#   FLEET_ENROLLMENT_TOKEN - from Kibana Fleet UI for the target policy
#   FLEET_SERVER_URL       - Fleet Server address

# 3. Deploy
docker-compose up --build -d
```

## SSL Certificates

Certificates are auto-generated by the setup container on first run using `elasticsearch-certutil`. They are stored in the external Docker volume `certs` and shared across all services.

**Get the CA fingerprint**:

```bash
docker cp es01:/usr/share/elasticsearch/config/certs/ca/ca.crt /tmp/.
openssl x509 -in /tmp/ca.crt -noout -fingerprint -sha256 | cut -d "=" -f 2 | sed 's/://g'
```

Certificates are only regenerated if they are missing. To force regeneration, remove the `certs` volume and recreate it:

```bash
docker-compose down --remove-orphans
docker volume rm certs
docker volume create certs
docker-compose up --build -d
```

## Useful Commands

```bash
# Check Elasticsearch cluster health
curl -k -u elastic:$ELASTIC_PASSWORD https://localhost:9200/_cluster/health?pretty

# View running containers
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# View service logs
docker logs es01 
docker logs kibana 
docker logs fleet-server 

# Generate Kibana encryption keys
docker exec -it kibana bin/kibana-encryption-keys generate

# Full teardown (destroys all data)
docker-compose down --remove-orphans --volumes
```

# Author 

Crafted with passion for detection engineering, powered by curiosity, and fueled by countless cups of coffee.

The original repository and ongoing development will be available at - [https://github.com/MatusMakay/Argus](https://github.com/MatusMakay/Argus).

<3 Matúš Makay
