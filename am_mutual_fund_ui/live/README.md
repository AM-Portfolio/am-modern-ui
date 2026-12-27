# Mutual Funds web workload

The MF application builds from this monorepo and serves `/app/mutual-funds/` on the product hostname. `/login` stays with the existing auth route. MF requests go through `/router/am/mf` on the product gateway.

## Dev rollout

1. Land the workflow and Helm values on the UI repo's `main`. Run **Mutual Fund UI** against the reviewed ref with its manual publish input. Record the GHCR digest and the run/attempt tag. The workflow publishes the image without rolling the cluster.
2. Land the GitOps catalog and sync-order changes first so the tag workflow recognizes the service. Pin the published MF image, then merge the dev ApplicationSet entry and MF overlay. The chart starts with ingress disabled. Verify the `am-mutual-fund-ui-dev` Deployment and Service in Headlamp under `am-apps-dev`, and verify the image digest against the published artifact.
3. Before enabling ingress, confirm the effective dev gateway upstream selects the dev MF backend, and verify an authenticated read using an approved test account. Provision the environment's public GrowthBook configuration in the MF ConfigMap. Verify the flag's environment and targeting before activating the shared `mutual-funds-enabled` flag.
4. Enable the existing-host prefix in the MF GitOps overlay. Verify the main dashboard, login return to a nested MF route, asset/config responses, and cross-tab logout and account changes. Test both a clean browser and a profile with an older Modern UI deployment. Enable `mutual-funds-standalone-navigation-enabled` only after the MF route is healthy. Repeat the gateway verification before enabling ingress in each later environment.

## Rollback

Revert the MF image pin and verify the previous digest in Headlamp for an image rollback. For a routing rollback, disable `mutual-funds-standalone-navigation-enabled`, revert the ingress values, refresh Argo CD, and verify the exact MF Ingress appears as an extraneous resource. The dev fleet uses `prune: false`. With the operator's approval, run an Argo CD selective sync that prunes only `networking.k8s.io:Ingress:am-mutual-fund-ui-dev`. Verify that the resource is gone and that `/app/dashboard` and `/login` still work.
