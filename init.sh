#!/bin/bash

echo ""
echo "  ARGUS — Security Monitoring Stack"
echo "  ===================================="
echo ""

docker volume create certs > /dev/null 2>&1
docker network create siem-ng > /dev/null 2>&1

echo "[*] Infrastructure ready — volumes and network are in place."
echo "[*] Firing up Elasticsearch & Kibana — grab a coffee, this takes a moment."

docker-compose up --build -d > /dev/null 2>&1

echo "[+] Core stack is up."
echo "[*] Waiting for Kibana to start..."

sleep 120

echo "[*] Deploying Fleet Server — agents reporting for duty..."

cd ./extensions/fleet
docker-compose up --build -d > /dev/null 2>&1

echo ""
echo "  ===================================="
echo "  [+] Argus is online. All systems go."
echo "  [+] Nothing moves without you knowing."
echo "  ===================================="
