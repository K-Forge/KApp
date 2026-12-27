# The public edge: nginx with the list of routes the phones may reach (nginx.conf, generated from routes.json).
#
# nginx's own unprivileged build, pinned by digest (1.29.8, Alpine, slim): it runs as a user that is not root, listens
# above 1024 and writes only to /tmp. The tag is kept next to the digest so a person can read what is pinned.
FROM nginxinc/nginx-unprivileged:1.29.8-alpine-slim@sha256:59678856b05324b7f6371f26eb1520be7fcd8bdc8ab380fc4913db8503e5a842

COPY nginx.conf /etc/nginx/nginx.conf

# Nothing of the image's own start-up scripts: they edit files in /etc/nginx, and this one runs read-only.
ENTRYPOINT []
CMD ["nginx", "-g", "daemon off;"]

HEALTHCHECK --interval=15s --timeout=3s --retries=5 CMD wget -q -O - http://127.0.0.1:18443/edge-health || exit 1
