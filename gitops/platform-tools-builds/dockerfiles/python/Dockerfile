# The platform engineer's template for a Python service (decisions 48
# and 60). The build context is the service's directory under apps/: its
# requirements.txt, its app.py, and anything else it ships, such as the
# store's static/covers.
#
# The result is an app volume, not a runnable image: no OS and no Python,
# only the service's code and its dependencies. The pod runs the platform's
# Python runtime unmodified and mounts this image at /app as a Kubernetes
# image volume (gitops/music-store-apps/workloads.yaml). The runtime comes
# from the pointer gitops/runtimes/python.yaml, so a Python patch needs no
# rebuild here.
#
# The deps stage installs the dependencies with the runtime line's own
# Python, Bitnami's Python on Photon 5 from Tanzu Hub through the Harbor
# proxy cache (decision 46), so native wheels such as psycopg2-binary match
# its ABI (cpython-314, glibc). A patch release keeps that ABI. A new minor
# is a new runtime line, and this tag moves with it.
FROM depot.kube-system.svc/tanzu-platform-content/containers/photon-5/python:3.14.10-photon-5-r1 AS deps

COPY requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir --root-user-action=ignore --target /deps -r /tmp/requirements.txt

# An image volume mounts the image's root at the mount path, so the files
# go at /: app.py lands at /app/app.py and the dependencies at /app/deps.
FROM scratch

COPY --from=deps /deps /deps
COPY . /
