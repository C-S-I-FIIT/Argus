#!/bin/bash
set -e

bash -c '
  # --- Check mandatory environment variables ---
  if [ -z "${ELASTIC_PASSWORD}" ]; then
    echo "ERROR: Set the ELASTIC_PASSWORD environment variable in the .env file"
    exit 1
    fi
  if [ -z "${KIBANA_PASSWORD}" ]; then
    echo "ERROR: Set the KIBANA_PASSWORD environment variable in the .env file"
    exit 1
  fi

  if [ -z "${ELASTIC_SERVER}" ]; then
    echo "ERROR: Set the ELASTIC_SERVER environment variable in the .env file"
    exit 1
    fi
  if [ -z "${ELASTIC_PORT}" ]; then
        echo "ERROR: Set the ELASTIC_PORT environment variable in the .env file"
        exit 1
        fi
  if [ -z "${KIBANA_SERVER}" ]; then
    echo "ERROR: Set the KIBANA_SERVER environment variable in the .env file"
    exit 1
    fi
if [ -z "${KIBANA_PORT}" ]; then
    echo "ERROR: Set the KIBANA_PORT environment variable in the .env file"
    exit 1
  fi

  mkdir -p config/certs

  # --- Generate CA only if missing ---
  if [ ! -f config/certs/ca/ca.crt ] || [ ! -f config/certs/ca/ca.key ]; then
    echo "INFO: Creating CA"
    bin/elasticsearch-certutil ca --silent --pem -out config/certs/ca.zip
    unzip -qo config/certs/ca.zip -d config/certs
  else
    echo "INFO: CA already exists, skipping generation"
  fi

  # --- Generate component certs only if missing ---
  if [ ! -f config/certs/es01/es01.crt ] || [ ! -f config/certs/kibana/kibana.crt ] || [ ! -f config/certs/fleet-server/fleet-server.crt ]; then
    echo "INFO: Creating certs for ELK components"
    cat > config/certs/instances.yml <<EOF
instances:
  - name: es01
    dns:
      - ${ELK_PRODUCTION_DOMAIN}
    ip:
      - ${ELK_PRODUCTION_IP}
  - name: kibana
    dns:
      - ${ELK_PRODUCTION_DOMAIN}
    ip:
      - ${ELK_PRODUCTION_IP}
  - name: fleet-server
    dns:
      - ${ELK_PRODUCTION_DOMAIN}
    ip:
      - ${ELK_PRODUCTION_IP}
EOF

    bin/elasticsearch-certutil cert --silent --pem \
      -out config/certs/certs.zip \
      --in config/certs/instances.yml \
      --ca-cert config/certs/ca/ca.crt \
      --ca-key config/certs/ca/ca.key
    unzip -qo config/certs/certs.zip -d config/certs
  else
    echo "INFO: Certificates already exist, skipping generation"
  fi

  echo "INFO: Setting certs and directory permissions"
  chown -R root:root config/certs
  find config/certs -type d -exec chmod 750 {} \;
  find config/certs -type f -exec chmod 640 {} \;

  echo "INFO: Waiting for Elasticsearch to start..."
  until curl --silent --cacert config/certs/ca/ca.crt "${ELASTIC_SERVER}:${ELASTIC_PORT}/" | grep -q "missing authentication credentials"; do
    sleep 30
  done

  echo "INFO: Setting kibana_system password"
  until curl -s -X POST --cacert config/certs/ca/ca.crt -u "elastic:${ELASTIC_PASSWORD}" \
    -H "Content-Type: application/json" \
    "${ELASTIC_SERVER}:${ELASTIC_PORT}/_security/user/kibana_system/_password" \
    -d "{\"password\":\"${KIBANA_PASSWORD}\"}" | grep -q "^{}"; do
    sleep 10
  done

  echo "INFO: Elasticsearch/Kibana setup complete!"
'
