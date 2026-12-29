#!/usr/bin/env bash
# Show that an app cannot bring its own runtime: asks the music store
# cluster, as a server-side dry run, to accept a Deployment that names a
# Python image from Docker Hub. The admission policy runtime-from-platform
# refuses it. Nothing is created.
#
#   demos/runtime-patching/guardrail.sh <shop context>
#
# <shop context> is your kubectl context for the music store VKS cluster.
# Needs kubectl. Prints no secret.
set -euo pipefail
SHOP_CONTEXT=${1:?usage: $0 <shop context>}

if out=$(kubectl --context "$SHOP_CONTEXT" -n music-store apply --dry-run=server -f - 2>&1 <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: brings-its-own-python
  labels:
    goad/runtime-line: python-3.14
spec:
  selector:
    matchLabels:
      app: brings-its-own-python
  template:
    metadata:
      labels:
        app: brings-its-own-python
        goad/runtime-line: python-3.14
    spec:
      containers:
        - name: app
          image: docker.io/library/python:3.14@sha256:0000000000000000000000000000000000000000000000000000000000000000
YAML
); then
  echo "The cluster accepted it: the admission policy is not working. See README.md." >&2
  exit 1
fi
echo "$out"
grep -q runtime-from-platform <<<"$out" || exit 1
