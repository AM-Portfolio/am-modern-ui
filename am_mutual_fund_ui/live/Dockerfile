FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /app
COPY am_common/ am_common/
COPY am_design_system/ am_design_system/
COPY am_library/ am_library/
COPY am_auth_ui/ am_auth_ui/
COPY am_analysis/ am_analysis/
COPY am_market/ am_market/
COPY am_mutual_fund_ui/ am_mutual_fund_ui/
RUN set -e; for module in am_common am_design_system am_auth_ui; do \
    (cd "$module" && flutter pub get && dart run build_runner build --delete-conflicting-outputs); \
    done
WORKDIR /app/am_mutual_fund_ui/live
RUN flutter pub get && flutter build web --release \
    --base-href /app/mutual-funds/ --pwa-strategy=none \
    --no-wasm-dry-run --no-web-resources-cdn --no-tree-shake-icons

FROM nginx:alpine
LABEL org.opencontainers.image.source="https://github.com/AM-Portfolio/am-modern-ui"
COPY --from=build /app/am_mutual_fund_ui/live/build/web/ /usr/share/nginx/html/app/mutual-funds/
COPY am_mutual_fund_ui/live/nginx.conf /etc/nginx/mf-ui.conf
COPY am_auth_app/nginx.profiles/security-headers.inc /etc/nginx/mf-security-headers.inc
USER 1000
EXPOSE 8080
ENTRYPOINT ["nginx", "-g", "daemon off;", "-c", "/etc/nginx/mf-ui.conf"]
