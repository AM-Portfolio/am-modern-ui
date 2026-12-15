# Multi-stage Flutter web build for standalone am-auth-ui pod
FROM ghcr.io/cirruslabs/flutter:stable AS build-env

ARG BUILD_ID=local
ENV BUILD_ID=$BUILD_ID

WORKDIR /app

COPY am_common/ ./am_common/
COPY am_design_system/ ./am_design_system/
COPY am_library/ ./am_library/
COPY am_analysis/ ./am_analysis/
COPY am_market/ ./am_market/
COPY am_auth_ui/ ./am_auth_ui/

RUN for d in am_common am_design_system am_auth_ui; do \
    echo "Generating code for $d..." && \
    cd /app/$d && flutter pub get && flutter pub run build_runner build --delete-conflicting-outputs; \
    done

COPY am_auth_app/pubspec.* ./am_auth_app/
WORKDIR /app/am_auth_app
RUN flutter pub get

COPY am_auth_app/ .
RUN flutter build web --release --base-href /auth-ui/ --dart-define=CONFIG_BASE_PATH=/auth-ui/ --pwa-strategy=none --no-wasm-dry-run --no-web-resources-cdn --no-tree-shake-icons

FROM nginx:alpine

COPY --from=build-env /app/am_auth_app/build/web /usr/share/nginx/html/auth-ui
COPY --from=build-env /app/am_auth_app/build/web/index.html /usr/share/nginx/html/index.html
COPY am_auth_app/nginx-docker.conf /etc/nginx/nginx-docker.conf
COPY am_auth_app/nginx.profiles/ /etc/nginx/profiles/
COPY am_auth_app/docker-entrypoint.sh /docker-entrypoint.sh

RUN chmod +x /docker-entrypoint.sh && \
    mkdir -p /tmp/nginx /tmp/client_temp /tmp/proxy_temp /tmp/fastcgi_temp /tmp/uwsgi_temp /tmp/scgi_temp && \
    touch /tmp/nginx.pid && \
    chown -R 1000:1000 /tmp/nginx /tmp/nginx.pid /tmp/client_temp /tmp/proxy_temp /tmp/fastcgi_temp /tmp/uwsgi_temp /tmp/scgi_temp /var/cache/nginx /var/log/nginx /usr/share/nginx/html /etc/nginx/profiles

USER 1000
EXPOSE 8080
ENTRYPOINT ["/docker-entrypoint.sh"]
