# Changelog

What changed in this repository, newest first. The reasons are in
[docs/decisions.md](docs/decisions.md).

## 2026-12-29 (Runtime patching demo)

### Added

- `demos/runtime-patching`: Renovate patches the music store's Python
  runtime end to end, from a TrueSource release through the signature
  check and a code owner's approval to Argo CD's rollout. `setup.sh` puts
  the shop one patch back first, `patch.sh` drives the demo, and
  `guardrail.sh` shows the admission policy refusing an app's own runtime.
- `scripts/broadcom-registry-token.sh` renews the Broadcom registry token,
  which expires every 2 days, in the repo secrets and the `lab`
  environment. With `--apply` it also starts the cloud admin's apply, which
  gives the token to Harbor. `docs/build.md` says when and how to use it.

### Changed

- Act 4 of `demos/from-discovery-to-patched` runs the new demo's
  `patch.sh`. Its `runtime-back.sh` is now `runtime-patching/setup.sh`.

## 2026-12-29 (Renovate as a GitHub App)

### Changed

- Renovate acts as the org's GitHub App `goad-renovate`, with a token
  minted per run, instead of a person's access token (decision 60). The
  secret `RENOVATE_TOKEN` is no longer used. A runtime patch now waits for
  a code owner's approval, which the person's admin bypass skipped.

## 2026-12-29 (Renovate patches the Python runtime)

### Added

- Renovate, `renovate.json` and the workflow `renovate.yml`: every hour it
  opens a pull request when Broadcom releases a patch of a runtime line
  in `gitops/runtimes` (decision 60). Once a code owner approves and the
  check passes, Renovate merges it.
- The workflow `verify-runtime.yml`: a pull request that changes a
  runtime pointer must name images signed by Broadcom, with SLSA
  provenance. The key is `.github/cosign/truesource.pub`.
- `demos/from-discovery-to-patched/runtime-back.sh`, which sets the shop
  one Python patch back before Act 4.

### Changed

- Act 4 of `demos/from-discovery-to-patched` patches the real music store:
  Renovate's pull request on the runtime pointer, its signature check,
  and Argo CD rolling every service. The example PHP manifest is gone.
- `demos/golden-path` step 2 shows the app volume Dockerfile and the
  runtime pointer.

## 2026-12-24 (kagent addon 0.2.1)

### Changed

- The kagent addon goes from the test build 0.2.1-test.1 to the release
  0.2.1. The same kagent 1.1.1 and Substrate v1.1.0.
- The Supervisor offers only 0.2.1 (`kagent_addon_versions`).

### Removed

- The test access of `am-agent-a` and `am-agent-b` to the Secrets in
  `kagent`.

## 2026-12-24 (kagent addon 0.2.1-test.1)

### Changed

- The kagent addon goes from 0.2.0 to the test build 0.2.1-test.1, which
  trusts private CAs through Substrate's own chart settings and accepts
  `namespacePolicies` in `helmValues`.
- For the test, agents in `am-agent-a` and `am-agent-b` may use the Secrets
  in `kagent`.

## 2026-12-24 (kagent addon 0.2.0)

### Changed

- The kagent addon goes from the test build 0.2.0-test.1 to the release
  0.2.0. The same kagent 1.1.1 and Substrate v1.1.0.
- The Supervisor offers only 0.2.0 (`kagent_addon_versions`).

## 2026-12-24 (kagent 1.1.1)

### Changed

- The kagent addon goes from 0.1.6 to the test build 0.2.0-test.1: kagent
  1.0.1 to 1.1.1, and its Substrate fork v1.0.0 to v1.1.0. kagent 1.1.1 can
  exchange an agent's Actor JWT for a token at an RFC 8693 endpoint, such as
  AgentMinder's. The addon manager never downgrades a cluster.
- The Supervisor offers both versions (`kagent_addon_versions`).

### Added

- kagent's egress gateway trusts the CA of the lab's shared AgentMinder
  (`gitops/agents/agentminder-lab-ca.crt`), besides the GOAD CA.

## 2026-12-22 (The agentic-ops apply makes one change at a time)

### Changed

- The `agentic-ops` workflow applies with `-parallelism=1`. AgentMinder can
  fail when it gets several writes at once.

## 2026-12-22 (MCP servers accept only their own tokens)

### Changed

- `metal-k8s-mcp`, `metal-avi-mcp` and `metal-vcf-mcp` accept an
  AgentMinder token only if its audience is the server's own URL, and only
  for the tools its scope names (decision 61). An intent scope and the
  blanket `tools` scope grant nothing at a server. A valid token that names
  no tool gets 403 `insufficient_scope`, and a 401 names the server's
  protected resource metadata.

### Added

- `tanzu/metal-music-app-agentic-system/tests/test_mcp_access.py`: who may
  call the three servers, and which tools.

### Removed

- `IDSP_GATEWAY_RESOURCE` and `VCF_MCP_OAUTH_AUDIENCES`, which made the
  servers accept tokens issued for the gateway.

## 2026-12-22 (The gateway has its own login to the MCP servers)

### Added

- `terraform/agentic-ops/backend-auth.tf`: for each MCP server, an app, a
  policy, a secret, a token provider and a credential, all named
  `goad-<name>-mcp-backend` (decision 61).

### Changed

- The AI Resource Servers use AgentMinder's Credential mode
  (`mcpAuthConfig`). The gateway calls each MCP server with a token issued
  for that server, instead of forwarding the agent's token.

## 2026-12-21 (Music store on the platform's Python)

### Changed

- The music store's services run the platform's Python runtime,
  unmodified, from the pointer `gitops/runtimes/python.yaml`, with their
  code as a read-only image volume at `/app` (decision 60). The Dockerfile
  template now builds that app volume, `FROM scratch`, with the
  dependencies in `/deps`. A Python patch is one commit to the pointer and
  needs no rebuild.
- The cart's and orders' disks mount at `/data`, not `/app/data`. The
  sqlite files on them are unchanged.
- The store saves uploaded covers to `UPLOAD_FOLDER`, an `emptyDir` at
  `/uploads`, and serves them at `/uploads/covers/`.

### Added

- The ValidatingAdmissionPolicy `runtime-from-platform` in
  `gitops/music-store-platform`: in the shop's namespace a Deployment
  must name its runtime line and run that line's image by digest.

## 2026-12-21 (Python runtime pointer)

### Added

- `gitops/runtimes/python.yaml`, the platform's Python runtime pointer:
  the line `python-3.14` pinned to one digest of Bitnami's Python on
  Photon 5 from Tanzu Hub (decision 60).

### Changed

- The Application `music-store-apps` is now made by an ApplicationSet of
  the same name in `terraform/platform-engineer`. It reads the pointer
  and sets the image `python-3.14` with `kustomize.images`. Nothing in the
  shop names that image yet, so the shop runs as before. The
  ApplicationSet adopts the existing Application, and Terraform forgets
  the old one with a `removed` block, without deleting it.

## 2026-12-17 (MCP servers accept the gateway's audience)

### Fixed

- The k8s and vcf agents crashed at start on AgentMinder 4.2 with `MCP
  initialize error 1003: AI Gateway: Backend authorization failed`. 4.2's
  gateway forwards the agent's token (`mcpAuthType: forward`, the 4.2
  default), whose `aud` is the server's gateway route, and the MCP servers
  only accepted their own URL. `manifest.yml` now gives each server its
  route: `IDSP_GATEWAY_RESOURCE` for k8s and avi, `VCF_MCP_OAUTH_AUDIENCES`
  for vcf.

## 2026-12-17 (SDK from AgentMinder)

### Changed

- `tanzu-apps` downloads the AgentMinder SDK from AgentMinder's release
  artifacts on its management host (`SDK_ARTIFACTS`), so the agents get the
  SDK of the AgentMinder that runs. Decision 59.

### Removed

- `scripts/mirror-agentminder-sdk.sh`, `SDK_IMAGE`, `SDK_TAG`, and the
  workflow's `packages: read`. The package
  `ghcr.io/modern-apps-5/agentminder-sdk` is no longer read.
## 2026-12-17 (AgentMinder serves its own SDK)

### Added

- `ssp.featureFlags.swagger` and `swagger.artifacts` in
  `terraform/cloud-admin/agentminder`: AgentMinder serves the release
  artifacts of the running build, the SDK wheel among them, at
  `https://mgmt-<hostname>/system/artifacts/` (management host only).
  About 1.1Gi more memory requests, for the Swagger pod.

## 2026-12-17 (AgentMinder 4.2)

### Changed

- AgentMinder goes from 4.1.2+2037 to 4.2.0+2351 (`ssp_chart_version`).
  4.1.x upgrades straight to 4.2. None of the values this repo sets were
  removed or renamed; 4.2 removes only `ssp.hostAliases.ingressIP`, which
  is not set here.
- The charts come from Broadcom's Helm repository,
  `https://packages.broadcom.com/artifactory/securityservices-helm`: 4.2 is
  not in the public `ssp_helm_charts` bucket. Both `helm_release`
  resources log in with the image registry's login, the Broadcom registry
  token (`BROADCOM_REGISTRY_USERNAME` and `BROADCOM_REGISTRY_TOKEN`), with
  `pass_credentials`: the index sends the chart download to
  `broadcom.jfrog.io`, and without it Helm got 401 there.
- The `agentminder` cluster's third worker, added first, gives the rollout
  room for 4.2's extra 2.5 GiB of memory requests.
## 2026-12-17 (AgentMinder cluster: three workers)

### Changed

- The `agentminder` cluster has three workers, not two. AgentMinder 4.2
  asks for about 19 GiB of memory, 2.5 GiB more than 4.1.2 (new
  `icfserver` and `vaultsvc`), and the 4.1.2 rollout already stalled with
  two workers at 97% of their memory requested. The workers are added
  before the 4.2 upgrade, so its rollout has room.

## 2026-12-17 (AgentMinder 4.1.2)

### Changed

- AgentMinder goes from 4.1.1+1673 to 4.1.2+2037: the default of
  `ssp_chart_version` in `terraform/cloud-admin/agentminder` (charts `ssp`
  and `ssp-infra`). None of the chart values this repo sets changed
  between the two releases. `SDK_TAG` in `tanzu-apps.yml` stays 4.1.1
  until the 4.1.2.2037 SDK is mirrored to
  `ghcr.io/modern-apps-5/agentminder-sdk`.
- The `agentminder` job logs in to Broadcom's AgentMinder registry with
  `BROADCOM_REGISTRY_USERNAME` and `BROADCOM_REGISTRY_TOKEN`, the token
  Harbor's proxy cache already uses. One Broadcom token covers both
  registries, so one secret is renewed instead of two.

### Removed

- The `lab` environment secrets `SSP_REGISTRY_USERNAME` and
  `SSP_REGISTRY_PASSWORD`. No workflow reads them.

## 2026-11-18 (Istio on the GitOps VKS cluster)

### Added

- The VKS Istio addon on `pe-gitops-cluster`, in
  `demos/platform-engineer-gitops-cluster`: `gitops/istio.yaml` pins
  `istio.kubernetes.vmware.com.1.28.10-vmware.1-vks.1`, and the `Cluster`
  has the label `addons.kubernetes.vmware.com/istio: enabled`. The demo
  gets a step for sidecar injection and how to add Kiali, which the addon
  does not include.

### Changed

- The demo's README connects to the cluster with the VCF Automation JWT
  authenticator and a `KUBECONFIG` that puts the cluster's exported file
  first, logs in to Headlamp with a service account token, removes the
  cluster's stale `~/.kube/config` entries after the demo, and has
  troubleshooting for each.

## 2026-11-17 (kagent's default model is Qwen)

### Fixed

- The kagent addon. `providers: false` in the AddonConfig failed the
  addon's template, because the addon always sets a default model, and the
  ClusterAddon stopped reconciling. The AddonConfig's `modelProvider` now
  points kagent's `default-model-config` at Qwen on Private AI Services,
  with the Secret `qwen` (decision 56).

## 2026-11-16 (kagent uses Private AI Services)

### Added

- The ModelConfig `qwen` in kagent: Qwen on Private AI Services, through
  `https://pais.goad.gpu.set.lab/api/v1/compatibility/openai/v1`. Its key
  is the Secret `qwen`, which ESO makes from the Secret Store KV
  `agents-qwen` (decision 56).
- The External Secrets Operator addon on the `agents` cluster, and the
  ClusterSecretStore `secret-store` in `gitops/agents-platform`.
- The variable `kagent_qwen_api_key` in `terraform/platform-engineer`, from
  the GitHub secret `KAGENT_QWEN_API_KEY`. It is a PAIS token for kagent
  alone, so revoking it affects nothing else. Empty skips the KV.

### Changed

- `terraform/platform-engineer` patches the generated namespace into the
  Application `agents-platform`, for the ClusterSecretStore and the
  ExternalSecret.

### Removed

- kagent's default model `default-model-config` (OpenAI `gpt-4.1-mini`),
  which the lab could not use. kagent has no default model, and every Agent
  names `qwen`.

## 2026-11-16 (Private AI Services login uses its name)

### Fixed

- The Private AI Services UI login. The built-in provider `sc` now has
  `issuerBaseUrl: https://pais.goad.gpu.set.lab`. Without it the issuer
  was the LoadBalancer IP, which the certificate does not cover, and the
  UI showed "unable to load OIDC provider".

## 2026-11-16 (kagent on its own cluster)

### Added

- The Supervisor offers the kagent addon. `terraform/vsphere-admin` registers
  the AddonRepository `kagent-oci-repo`, from the chart repository of
  `warroyo/vks-kagent-addon`, because only that root logs in as a
  Supervisor administrator (decision 56).
- The Supervisor Namespace `agents` and the VKS cluster `agents` on
  Kubernetes 1.37, with kagent, its Agent Substrate runtime (gVisor
  sandboxes) and cert-manager (decision 56).
- The kagent UI at `kagent.goad.gpu.set.lab`, over HTTPS, through the
  Gateway `kagent` in `gitops/agents-platform` and its self-signed
  certificate. kagent has no login yet (decision 56).

### Changed

- `terraform/runner` is now `terraform/vsphere-admin`, the lab's vSphere
  admin root. Its state keeps the name `goad-runner`. Anyone with a local
  `terraform.tfvars`, `backend.hcl` or `.secrets/` in the old directory
  moves them to the new one and runs `terraform init` again.

No model or agent is set up yet.

## 2026-11-16 (Chat checks the model's certificate; imports removed; pull request rules)

### Changed

- `.github/CODEOWNERS` names the team. With the main ruleset requiring a
  code owner's review, a workflow's approval never counts (decision 55).
- `music-store-images` opens the deploy pull request from a job on
  `ubuntu-latest`. The lab runner's job only pushes the branch.
- The `import` blocks are removed: the Cloud Foundry space and services
  in `terraform/platform-engineer`, the Harbor retention policy in
  `terraform/cloud-admin/org`, and the Service `ingress-nginx-mgmt-dns` in
  `terraform/cloud-admin/agentminder`. All of them are in the lab's state.
- The music store images are `8bfbc79f6a70`, the first with
  `OPENAI_CA_FILE`. The chat no longer sets `OPENAI_TLS_VERIFY=false`: it
  checks `pais.goad.gpu.set.lab` against the GOAD CA (decision 53).

## 2026-11-13 (The Broadcom proxy cache keeps its images)

### Changed

- The Harbor proxy cache project `tanzu-platform-content` keeps every
  cached image. Harbor's own policy kept only images pulled in the last 7
  days, so the music store's base image was dropped and the next build
  needed Broadcom again (decision 54).

## 2026-11-13 (Private AI Services by name, with a GOAD CA)

### Added

- `pais.goad.gpu.set.lab`: a Gateway of class `avi-lb` and an HTTPRoute
  in the private-ai Supervisor Namespace, published by Avi DNS, in front
  of Private AI Services (`gitops/private-ai/ingress.yaml`).
- The GOAD CA: `scripts/goad-ca.sh` makes it, its key is the GitHub
  secret `GOAD_CA_KEY`, and the platform engineer Terraform writes the
  Secret `goad-ca` that cert-manager issues from.
- Avi checks the PAIS certificate: a `RouteBackendExtension` and the
  `PKIProfile` `goad-ca`.

### Changed

- Private AI Services serves the GOAD CA's certificate
  (`tlsSecretRef`).
- The shop's chat trusts the GOAD CA (`OPENAI_CA_FILE`), and its model URL
  is the name.
- The incident agents call the name and trust the GOAD CA; the `goad-qwen`
  binding names it.

### Removed

- `model_proxy.py` and `pais-root.pem` from the incident agents.

## 2026-11-10 (Architecture explorer)

### Added

- `docs/architecture-explorer.html`: the whole GOAD architecture from the
  hosts up as one layered drawing, with a persona lens and a layer rail
  that peels off the layers above the one picked. The README links it.

## 2026-11-09 (Pen test check 6: the virtual patch on the board)

### Added

- Pen test check 6: the always-on probe in namespace `pen-test` sends the
  CVE-2021-41773 exploit to the users VM every 30 seconds. It passes when
  vDefend IDPS resets the connection, so it is red while the rule is in
  detect and violet while the virtual patch is on.
- The Grafana board "Pen test" draws the path to the users VM through
  the IDPS bar, and has check 6 in its history.

### Changed

- `demos/vdefend-virtual-patching`, `demos/pen-test-dashboard` and
  `docs/security-architecture.md` describe check 6.

## 2026-11-09 (vDefend Distributed IDPS for the users VM)

### Added

- `terraform/security-admin/idps.tf`: a vDefend Distributed IDPS policy
  for the users VM `music-users`, in the goad org's NSX project `goad`.
  The rule `users-vm-inbound` is in detect mode.
- `demos/vdefend-virtual-patching`: an exploit against the users VM,
  logged in detect mode and reset in prevent mode.
- Decision 52.

### Changed

- `docs/build.md` lists per-cluster DFW and IDPS as a lab prerequisite.
- `docs/security-architecture.md` and `terraform/security-admin/README.md`
  describe the IDPS policy.

## 2026-11-04 (Workflows: the lab environment)

### Changed

- Every job on the self-hosted runner in `.github/workflows/` uses the
  GitHub environment `lab`, which deploys only from `main`. A run on any
  other branch stops before it gets a secret.
- `docs/github-workflows.md` and `CONTRIBUTING.md` describe it.

Repository settings changed at the same time: the environment `lab` was
created, with `main` as its only deployment branch.
## 2026-11-04 (Workflows: plans show only what changes)

### Added

- `.github/actions/tf-plan`: plans a Terraform root and shows, in the log
  and on the run's summary page, only the action and address of each
  changed resource. The saved plan that the apply step uses is unchanged.

### Changed

- `cloud-admin`, `platform-engineer`, and `security-admin` plan with
  `tf-plan`. Their logs and summaries no longer print the full plan, whose
  attribute values are public in a public repository. `agentic-ops`
  already did this.
- `CONTRIBUTING.md`: the rule for changes to `main`.

Repository settings changed at the same time: the `main` ruleset now needs
a pull request with one approval. Maintainers and admins can bypass the
approval when they merge, but not push to `main` directly.

## 2026-11-03 (Workflows: locked down for a public repository)

### Changed

- Every action from outside this repository is pinned to a commit SHA in
  `.github/workflows/`.

### Added

- `.github/dependabot.yml`: weekly updates of the pinned actions, in one
  pull request.
- `CONTRIBUTING.md`: the rules for workflows on the self-hosted runner.

Repository settings changed at the same time: a workflow from a pull request
by any outside contributor needs approval, `GITHUB_TOKEN` can no longer
approve pull requests, and secret scanning with push protection is on.

## 2026-11-03 (Cloud admin: kro removed)

### Removed

- `terraform/cloud-admin/org-config/kro.tf`: the project `kro-authors`,
  its Supervisor Namespace, and the platform engineer group's `edit` role
  in it. The outputs `kro_authors_project` and `kro_authors_namespace`, and
  the variable `kro_authors_project`, are removed too. Decision 51.

## 2026-11-03 (Docs: public release, part 3)

### Added

- `docs/adapt-to-your-lab.md`: every lab value, address, and GitHub name
  to change to build GOAD in another lab, and where each one lives.
- `docs/build.md`: what the lab needs beyond VCF Automation (NSX with
  vDefend, VCF Operations, the directory, a state backend, a runner), the
  steps for `terraform/cloud-admin/ops` (1d) and
  `terraform/security-admin` (5), a vDefend check, and where each secret
  comes from on a first build.

### Changed

- `docs/build.md`: the agentic ops and later steps are renumbered. Tear
  down destroys `security-admin` before the platform engineer, and
  `cloud-admin/ops` at any time.
- `docs/architecture.md`: six Terraform roots, not five; the diagram has
  the security admin and the VCF Operations content.
- `docs/github-workflows.md`: lists `security-admin` and
  `music-store-images`, and every path that starts `tanzu-apps`.
- `docs/terraform-state.md`: the state table lists
  `terraform/security-admin`; the shared values list `nsx_password` and
  the `ops` root's copy of `ops_password`.
- `terraform/runner/README.md`: lists the secret
  `SECURITY_ADMIN_NSX_PASSWORD`.
- `README.md`: the intro says what GOAD is and why it exists. The
  persona table is one line per persona and what it owns, and the diagram
  is an architecture picture, `docs/images/architecture.svg`. The
  repository layout moves to `CONTRIBUTING.md`, and lists
  `terraform/security-admin/`.
- The README, `docs/architecture.md`, `docs/build.md`, the incident apps'
  README, and the picture say that Tanzu Platform's runtime is a VKS
  cluster, where the apps pushed to it run.
- `docs/architecture.md`: "Who owns what", the detailed persona table
  that was in the README.

## 2026-11-03 (Docs: public release, part 2)

### Added

- `docs/architecture.md`: what runs where, and the full automation flow,
  moved from the README.
- `docs/build.md`: what the lab needs, the first build, checks, tear
  down, and things to know, moved from the README's Quickstart.
- `docs/github-workflows.md`: running the roots from GitHub, moved from
  the README.
- `CONTRIBUTING.md`: where a file goes, and adding a namespace for Argo
  CD, moved from the README's Layout.

### Changed

- `README.md` is now an overview: the personas, a persona-level diagram,
  how to build it, the layout, and the documents, grouped. It no longer
  repeats `docs/terraform-state.md`.
- "Joining a demo that is already built" is now a short section in
  `docs/build.md` that points to `docs/terraform-state.md`, which already
  has the setup.
- The shop's login is no longer written in the docs.

## 2026-11-03 (Docs: public release, part 1)

### Removed

- `docs/master-design-v5.md`, `docs/execution-plan.md`, and
  `docs/walkthrough-script.md`: internal planning documents, not for
  readers of a public repository. The README no longer lists them.

### Changed

- Personal names and addresses in `README.md`, `docs/decisions.md`, and
  this changelog are replaced by roles.
- The README's "No GPU" note no longer carries presenter instructions.

## 2026-11-03 (Agentic ops engineer: cleanup)

### Removed

- The `sc-*` `import` blocks in `terraform/agentic-ops/tools.tf` and the
  `removed` blocks in `terraform/platform-engineer/tanzu.tf`. Both are
  applied in the lab.
- `vcfa` and `kubernetes` from the `terraform/agentic-ops` lock file. The
  old data sources are out of the state.
- The old state `goad-cloud-admin-agentminder-registration`, deleted from
  Gitea after the first clean `agentic-ops` plan.

## 2026-11-02 (Agentic ops engineer)

### Added

- The agentic ops engineer, a fifth persona and the developer for agents
  (issue #91). Decision 50.
- `terraform/agentic-ops`, moved from
  `terraform/cloud-admin/agentminder-registration`. Resource addresses are
  the same. The state is `goad-agentic-ops`.
- `.github/workflows/agentic-ops.yml`, the same shape as `security-admin.yml`.
  It never prints the plan, as the job it replaces did.
- The repository secrets `AGENTIC_OPS_AGENTMINDER_CLIENT_ID` and
  `AGENTIC_OPS_AGENTMINDER_CLIENT_SECRET`.

### Changed

- The root logs in to AgentMinder with the variables `agentminder_client_id`
  and `agentminder_client_secret`. It has no `vcfa` or `kubernetes`
  provider, reads no remote state, and needs no `TF_HTTP_PASSWORD`. The
  cloud admin copies the client once from the Secret
  `ssp-ssp-secret-defaulttenantclient`.
- The `sc-*` services and `incident_sidecar_token` moved from
  `terraform/platform-engineer` to `terraform/agentic-ops`. The new root
  imports them. The platform engineer's root has a `removed` block for each,
  with `destroy = false`, so either root can apply first.
- `INCIDENT_SIDECAR_TOKEN` is read by `agentic-ops.yml` and `tanzu-apps.yml`,
  no longer by `platform-engineer.yml`.
- A first build runs `cloud-admin`, `platform-engineer`, `agentic-ops`,
  `security-admin`, then `tanzu-apps`. `cloud-admin` no longer fails once and
  needs a second run.
- README, `docs/terraform-state.md`, the runner README and the incident
  apps' README name the agentic ops engineer as owner.

### Removed

- The job `agentminder-registration` in `cloud-admin.yml`.

### Manual steps

- Before the merge, move the state: `terraform init -migrate-state` in
  `terraform/agentic-ops` with the new address. The first plan must show no
  changes except the `sc-*` imports.
- The cloud admin sets the two new repository secrets from the Secret in
  namespace `ssp`, without printing them. Commands are in
  `terraform/runner/README.md`.
- After the first clean plan, delete the old state
  `goad-cloud-admin-agentminder-registration` in Gitea.
- Remove the `removed` blocks in `terraform/platform-engineer/tanzu.tf` and
  the `import` blocks in `terraform/agentic-ops/tools.tf` once they are in
  every state.

## 2026-11-02 (Pen test dashboard: status codes)

### Changed

- The board "Pen test" shows the HTTP status code on each check, from
  the new recorded series `pen_test_status_code`. An attack that gets
  through shows its code in red, such as `⚠ SQLi 200`.
- Checks 1 and 2 (pod IP and Service, around Avi) are HTTP GETs in
  place of TCP connects, module `pen_test_around` in place of
  `pen_test_tcp`, so they have a status code too. They pass on code 0,
  no answer.

## 2026-11-02 (Pen test dashboard: the WAF too)

### Changed

- `demos/pen-test-dashboard/flip.sh` takes a layer: `deny` (the
  default), `waf`, or `all`. `waf` takes the Avi WAF out through the
  Application `music-store-apps`: it deletes the L7Rule `metal-store-waf`
  and the HTTPRoute filter that names it. This replaces the commit and
  revert the guide used to show every attack getting through.
- The demo guides no longer say which persona runs them.

## 2026-11-02 (Two pen test demos)

### Changed

- `demos/pen-test` is two demos: `demos/pen-test-dashboard`, which turns
  the default deny off and on and is watched on the board "Pen test"
  (`flip.sh`), and `demos/pen-test-manual`, the attacker pod run by hand
  (`run.sh`). Each has its own run guide.

## 2026-11-02 (Demos folder, pen test flip)

### Added

- `demos/`: one folder for each demo, with a run guide from nothing to
  the end of the demo. `demos/README.md` says what a demo folder holds.
- `demos/pen-test/flip.sh`: turns the music store's default deny off
  and on for a demo, through a kustomize patch on the Argo CD Application
  `music-store-platform`, and waits until the board "Pen test" shows it.

### Changed

- `scripts/pen-test` is now `demos/pen-test`, and its README is the
  demo's run guide: the presenter's own vcf context for the Argo CD
  namespace, the steps, the reset, and troubleshooting.

## 2026-11-02 (Automation walkthrough page)

### Added

- `docs/automation-walkthrough.html`: a page that walks through how the
  automation works, with a tab and a flow diagram for each persona: cloud
  admin, platform engineer, developer, agentic ops engineer, and security
  admin. It is written for readers who do not read the code. It shows the
  ownership planned in issue #91, where the agentic ops engineer owns the
  incident agents, their MCP servers, and their AgentMinder registration.

## 2026-10-30 (Security architecture)

### Added

- `docs/security-architecture.md`: the music store's security layers
  (vDefend, the Antrea tiers, the Avi WAF), who owns each, how each
  reaches the cluster, what the pen test proves, and what is not covered.
  Linked from the README and the walkthrough script.

### Changed

- The README lists the security admin as a built persona.

## 2026-10-30 (Pen test board colors)

### Changed

- The board "Pen test" colors a check by what happened to the traffic:
  violet blocked as intended, green allowed as intended, red wrong. The
  paths around Avi end at a wall for the default deny, and run on to the
  store, in red, only when open.

## 2026-10-30 (Pen test board)

### Added

- `gitops/music-store-platform/pen-test.yaml`: a blackbox exporter in
  namespace `pen-test` that runs the pen test's five checks every 30
  seconds, and a Role that lets the Prometheus agent find the store pod.
- `gitops/platform-tools-apps/dashboards/pen-test.json`: the board "Pen
  test", a canvas of the attacker's paths to the store and their history.
- `pen_test_pass` in `gitops/platform-tools-apps/rules.yml`.

### Changed

- The Prometheus agent on the music store cluster has its own service
  account, `prometheus-agent`, and scrapes the pen test.

## 2026-10-30 (Pen test for the security demo)

### Added

- `scripts/pen-test`: an attacker pod in `music-store` that checks the
  shop is reachable only through the Avi WAF.

## 2026-10-30 (The shop's network policy)

### Added

- `gitops/music-store-apps/network-policy.yaml`: the calls between the
  shop's services, an Antrea NetworkPolicy in the application tier.
- `gitops/music-store-platform/network-policy.yaml`: the default deny for
  namespace `music-store`, and an allow for the monitoring probes from
  `platform-tools` (decision 49).

## 2026-10-30 (Security admin: vDefend guardrails)

### Added

- `terraform/security-admin` and the workflow `security-admin`: the
  music store's vDefend policy in NSX, pushed into its VKS cluster as an
  Antrea ClusterNetworkPolicy. One rule: only Avi's service engines reach
  the store on TCP 5000 (decision 49). The NSX password is the GitHub
  secret `SECURITY_ADMIN_NSX_PASSWORD`.

## 2026-10-30 (No image build for Markdown)

### Changed

- `.github/workflows/music-store-images.yml`: a push that changes only
  Markdown under `apps/music-store` no longer builds images. The README
  edit in #74 built `02e625f06606`, the same code as `ff4cf83e2310`.

## 2026-10-30 (Antrea NSX integration on the music store cluster)

### Added

- `gitops/music-store/antrea-nsx.yaml`: the cluster's Antrea AddonConfig
  with `antreaNSX.enable`, so NSX registers it as a container cluster for
  the security admin's vDefend policy (decision 49).
- `gitops/music-store-apps/workloads.yaml`: the pods carry `app-name`,
  `service-name` and `env`, which the NSX groups and Antrea rules match.

## 2026-10-30 (The shop runs from its images)

### Changed

- `gitops/music-store-apps/workloads.yaml`: store, cart, order and chat
  run `depot.kube-system.svc/music-store/<service>`, with no install at
  start and no source ConfigMaps. `kustomization.yaml` sets the tag in
  `images:`, first `ff4cf83e2310`; the workflow `music-store-images`
  opens a pull request with each new tag.

### Removed

- `gitops/music-store-apps/src/` and `covers/`: the code and the covers
  are in `apps/music-store/` and baked into the images (decision 48).

## 2026-10-30 (BuildKit trusts Harbor for its token)

### Fixed

- `gitops/platform-tools-builds/tasks.yaml`: the `buildkit` step adds
  Harbor's CA to a bundle in `SSL_CERT_FILE`. The first build failed on
  `Post "https://depot.kube-system.svc/service/token": x509`, because
  `buildkitd.toml`'s `ca` does not cover the token request.

## 2026-10-30 (Two workers for the platform tools cluster)

### Changed

- `gitops/platform-tools/cluster.yaml`: the worker pool goes from 1 to 2
  `best-effort-large` nodes. The one worker had all 3920m of its CPU
  requested, and Tekton's pods stayed Pending.

## 2026-10-30 (Deploy key KV in base64, cert-manager for Tekton)

### Fixed

- `terraform/platform-engineer/secrets.tf`: the KV
  `platform-tools-git-deploy-key` holds the deploy key base64 encoded, and
  the `ExternalSecret` `git-deploy-key` decodes it. Secret Store does not
  escape a value with newlines, and OpenBao refused the write with
  `error parsing JSON`.
- `gitops/platform-tools/cert-manager.yaml`: the cert-manager addon on the
  platform tools cluster. The Tekton operator's chart makes cert-manager
  Certificates and failed to install without it.

## 2026-10-30 (The platform engineer builds the music store's images)

### Added

- `gitops/platform-tools/tekton.yaml`: the VKS addon `tekton-operator` on
  the platform tools cluster, which gets the label
  `addons.kubernetes.vmware.com/tekton-operator: enabled` (decision 48).
- `gitops/platform-tools-builds/`, synced by the new Application
  `platform-tools-builds` into namespace `music-store-builds` (Pod
  Security privileged): the TektonConfig, the Tasks `git-clone` and
  `buildkit`, the Pipeline `music-store-images`, the Harbor CA, the
  `ExternalSecret`s `harbor-push` and `git-deploy-key`, the ServiceAccount
  `pipeline-starter`, and the Dockerfile template `dockerfiles/python`.
- `terraform/platform-engineer/secrets.tf`: the KVs
  `platform-tools-harbor-push` and `platform-tools-git-deploy-key`.
  `platform-engineer` now reads `MUSIC_STORE_HARBOR_ROBOT_SECRET` too.
- `.github/workflows/music-store-images.yml`: on a push to main under
  `apps/music-store/`, starts the Pipeline, waits, and opens a pull request
  with the new image tags.
- `scripts/music-store-build-kubeconfig.sh`: stores `pipeline-starter`'s
  kubeconfig as the GitHub secret `MUSIC_STORE_BUILD_KUBECONFIG`.
- `apps/music-store/`: the shop's code, copied from
  `gitops/music-store-apps/src/`, with the covers in `store/static/covers/`.
  The running shop still uses `src/` until the first images are built; the
  next change switches it to the images and removes `src/`.

## 2026-10-30 (Harbor: proxy cache for Broadcom's content registry, and the music store's project)

### Added

- `terraform/cloud-admin/org/harbor.tf`: a public proxy cache project,
  `tanzu-platform-content`, in the Supervisor's Harbor at
  `https://10.47.7.12`, for `tanzu-platform-content.packages.broadcom.com`
  (decision 46). Pull
  `10.47.7.12/tanzu-platform-content/containers/photon-5/python:3.14.10-photon-5-r1`
  with no login.
- New `cloud-admin` secrets: `HARBOR_ADMIN_PASSWORD`,
  `BROADCOM_REGISTRY_USERNAME` and `BROADCOM_REGISTRY_TOKEN`. Add them to
  GitHub and to `terraform/cloud-admin/org/terraform.tfvars` before the
  next `cloud-admin` run.
- `terraform/cloud-admin/org/harbor.tf`: a public Harbor project,
  `music-store`, and the robot account `robot$music-store+builder`, which
  can push and pull only there (decision 47). Its secret is the new
  `cloud-admin` secret `MUSIC_STORE_HARBOR_ROBOT_SECRET`.

## 2026-10-28 (README names where Argo CD reads from)

### Fixed

- `README.md`: the introduction said a lab git server pulls a replica of
  this repository. Argo CD reads GitHub directly, and the lab's Gitea
  server holds only the Terraform state.

## 2026-10-28 (The platform engineer deploys the music store)

### Changed

- The developer writes the shop's code and does not deploy it. The
  platform engineer owns every music store Application (decision 45).
- `gitops/music-store-dev/users-vm/` moved into `gitops/music-store/`. The
  Application `music-store` syncs the users VM and the Job
  `shop-endpoints`, which runs in wave 3, after the cluster and the
  catalog. The Application `music-store-dev-vm` is removed.
- `gitops/music-store-dev/app/` is now `gitops/music-store-apps/`, and the
  Application `music-store-dev-app` is now `music-store-apps`.
- After the merge, apply the platform engineer root. Until then the two old
  Applications show a missing path and change nothing. The apply removes
  them and creates `music-store-apps`, which adopts the running shop.

## 2026-10-28 (Docs match the current layout)

### Changed

- `README.md`: the flow diagram, quickstart, joining steps, workflow table,
  state table, and layout now include `agentminder-registration`, the
  `platform-tools` namespace and cluster, `music-store-platform`, Secret
  Store, the Gateway API shop, and the `tanzu-apps` workflow. The tear
  down destroys `agentminder-registration` before the platform engineer,
  whose space holds its services.
- `docs/terraform-state.md` and `terraform/runner/README.md` list every
  shared secret and repository secret the roots and workflows read.
- `terraform/platform-engineer/terraform.tfvars.example` names
  `vcfa_api_token` instead of the old `vcfa_password`, and the platform
  tools' and incident apps' secrets.
- `gitops/README.md`, the root READMEs, `docs/execution-plan.md`, and
  `docs/walkthrough-script.md` describe what is built on 2026-10-28.

## 2026-10-28 (Remove app/music-store)

### Removed

- `app/music-store/`: the shop's earlier container manifests, which nothing
  deployed (decision 44). The running shop is `gitops/music-store-dev/app`.
  Git history has the old manifests, including the traffic generator.

## 2026-10-28 (Shop on Gateway API)

### Changed

- `gitops/music-store-dev/app/kustomization.yaml` lists the Gateway
  `metal-store`, the HTTPRoute `metal-store-frontend` and the L7Rule
  `metal-store-waf` instead of the deleted `ingress.yaml`, so the
  Application `music-store-dev-app` builds again (decision 43).
- `gitops/platform-tools/cluster.yaml` sets `serviceDomain`, which the
  helm-controller addon 1.5.5 needs.
- `manifest.yml` no longer pins the shop's address.

### Added

- `gitops/music-store/cert-manager.yaml`: the VKS cert-manager addon on the
  music store cluster.
- `gitops/music-store-platform/gateway-cert.yaml`: a self-signed wildcard
  certificate for `*.goad.gpu.set.lab`, the Gateway's HTTPS certificate.

## 2026-10-28 (Platform tools cluster for the incident demo's tools)

### Added

- `gitops/platform-tools/`: the VKS cluster `platform-tools` and its ESO
  addon, in the new Supervisor Namespace `platform-tools` (decision 42).
- `gitops/platform-tools-apps/`: Zammad, Grafana with its four boards and
  the topology panel, Prometheus and the blackbox exporter, in namespace
  `incident-tools` of that cluster. Their Secrets come from Secret Store
  through ESO. The Application `platform-tools-apps` syncs it.
- `gitops/music-store-platform/platform-tools.yaml`: namespace
  `platform-tools` on the music store cluster, with a blackbox exporter, a
  Prometheus agent that remote-writes to the tools cluster, and the service
  account `goad-k8s-mcp` with a token that does not expire.
- `terraform/platform-engineer`: the namespace `platform-tools`, the KVs
  `platform-tools-grafana`, `platform-tools-zammad` and
  `platform-tools-qwen`, the `ManagedEntity` `platform-tools-cluster` and
  the Application `platform-tools-apps`. New variables
  `incident_grafana_admin_password`, `incident_zammad_db_password` and
  `incident_zammad_admin_password`, from the GitHub secrets
  `INCIDENT_GRAFANA_ADMIN_PASSWORD`, `INCIDENT_ZAMMAD_DB_PASSWORD` and
  `INCIDENT_ZAMMAD_ADMIN_PASSWORD`.
- `terraform/cloud-admin/agentminder`: the Service `ingress-nginx-mgmt-dns`
  for `mgmt-agentminder.goad.gpu.set.lab`, imported.

### Changed

- The walk is `scripts/incident-walk.sh` and `scripts/incident-walk.py`.
- `manifest.yml` no longer pins Grafana's and Zammad's addresses.
- The architecture board lists what runs now, with no addresses.

### Removed

- `incident-demo/`: `apply.py`, the earlier Kubernetes agents and MCP
  servers, CLM's manifest, the custom probe, `BLANKS.md`, `RUNBOOK.md` and
  `secrets/templates.yaml`. Git history has them.

## 2026-10-28 (Runner loops instead of restarting)

### Changed

- `terraform/runner`: `runner_commit` is now supervisor-github-runner
  `4fe17f0`. Each runner pod has two containers. `minter` holds the GitHub
  App's key and mints one just-in-time registration at a time. `runner`
  runs one job, cleans up, and waits for the next. Before, the container
  exited after every job, and Kubernetes waited up to five minutes before
  restarting it, so queued jobs sat with no runner.
- `runner.tf` also reads `mint.sh` and puts it in the scripts' ConfigMap.

## 2026-10-28 (Cloud admin stage 4: AgentMinder registration)

### Added

- `terraform/cloud-admin/agentminder-registration`: the cloud admin's fourth
  stage. It registers the incident demo's AgentMinder objects with the
  restapi provider: the MCP resource servers `goad-avi-mcp`, `goad-k8s-mcp`
  and `goad-vcf-mcp`, the clients `py-goad-lb`, `py-goad-k8s`, `py-goad-vcf`
  and `py-goad-incident-response`, one role policy for each diagnostic
  client, and each client in `AuthClientPolicy`. The state is
  `goad-cloud-admin-agentminder-registration`.
- It logs in to VCF Automation as `cloud-admin`, gets the AgentMinder
  cluster's kubeconfig, and reads the default tenant's admin OAuth client
  from the Secret `ssp-ssp-secret-defaulttenantclient`. Stage 3 is
  unchanged and has no outputs for it.
- It is a separate stage because the restapi provider needs AgentMinder
  running, and stage 3 creates it.
- `cloud-admin.yml` has a fourth job, `agentminder-registration`, after
  `agentminder`. It runs the `cf-token` action and never prints the plan,
  only each resource and its action.
- `imports.tf` in that root adopts the objects `register.py` made, so the
  running agents keep their IDs and secrets. Delete it after the first
  apply.
- A Stage 4 row in the README's cloud admin persona table.
- Decision 41.

### Changed

- The root also uses the `cloudfoundry` provider. It makes one
  user-provided service for each diagnostic agent, `am-lb-diagnostic-agent`,
  `am-k8s-diagnostic-agent` and `am-vcf-diagnostic-agent`, tagged
  `agentminder-client`, with `client_id`, `client_secret` and `gateway_url`.
  The secrets go from AgentMinder to Cloud Foundry without GitHub.
- `manifest.yml`: the three diagnostic agents bind their `am-*` service. The
  `AM_*` and `AGENTMINDER_*` env entries and the `((am_*))` vars are gone.
- `shared/sidecar/agentminder-env.sh` finds the bound service tagged
  `agentminder-client` in `VCAP_SERVICES` and exports the SDK's variables.
  `run-sidecar.sh` and `shared/trust/profile` source it, and `stage.sh` copies
  it into each agent's `sidecar/`.
- `tanzu-apps.yml` has no AgentMinder values and reads no Gitea state.
- The output `agent_client_secrets` is removed. `agent_clients` and
  `mcp_servers` stay, for people.
- A changed client secret reaches an app on `cf restart <app>`.

### Removed

- `incident-demo/agentminder/register.py`. Terraform does its work.
- The GitHub secrets `INCIDENT_AM_LB_CLIENT_SECRET`,
  `INCIDENT_AM_K8S_CLIENT_SECRET` and `INCIDENT_AM_VCF_CLIENT_SECRET` are no
  longer used. Delete them after the rollout.

## 2026-10-28 (Tanzu apps, one CLI install)

### Changed

- `tanzu-apps.yml` installs the cf CLI and its plugins once, in a new `cli`
  job, and gives them to the push jobs as an artifact. Each push job's cf
  login took from 26 seconds to almost 7 minutes when it installed the
  plugins itself. `cf-login` skips the download when the CLI is already in
  place, and has a `login: "false"` mode for the `cli` job.
- The runners have 4 CPU and 8Gi (`runner_resources` in `terraform/runner`;
  upstream gives 2 CPU and 2Gi). The cf CLI's first run builds a command
  cache by starting its plugin once per command, dozens at a time, which
  ran out of memory and got pods evicted. Applied by hand on 2026-10-28.
  With both changes, the CLI install takes 18 seconds once per run and a
  push job's login about 1 second. Whether the CLI can skip that cache is
  issue #42.

## 2026-10-27 (Tanzu apps, one job per app)

### Changed

- `tanzu-apps.yml` pushes each app in its own job, so each push has its
  own log and a failed app does not stop the others. The network policies
  are a last job, after every push.
- `platform-engineer.yml` gets its Cloud Foundry token from the new
  `.github/actions/cf-token`, which signs goad-deployer's client assertion
  with `openssl`. It no longer installs the cf CLI, whose first run installs
  about 140 MB of plugins and got a runner pod evicted for memory pressure.
- `cf-login` puts the CLI's `HOME` on the runner's work disk.

## 2026-10-27 (Tanzu apps workflow)

### Added

- `tanzu/metal-music-app-agentic-system/`: the incident demo's nine Cloud
  Foundry apps, one directory each, with `manifest.yml` and `stage.sh`
  (decision 40). The sources came from `incident-demo/mcp`, `pii`,
  `agents/orchestrator`, `agents/roles`, the agents' skills, and
  `tanzu-agents/sidecar` and `trust`.
- `.github/workflows/tanzu-apps.yml`: pushes them on every change on
  `main`. Needs the `INCIDENT_*` GitHub secrets.
- `.github/actions/cf-login`: installs the cf CLI from the foundation and
  logs in as `goad-deployer`.
- `terraform/platform-engineer/tanzu.tf`: the space and its six
  user-provided services, imported. New variables `incident_qwen_api_key`,
  `incident_k8s_token`, `incident_sidecar_token`, and provider
  `cloudfoundry/cloudfoundry`.

### Removed

- `incident-demo/tanzu-agents/` (`push.py` and the four manifests).

## 2026-10-27 (AgentMinder SDK mirror)

### Added

- `scripts/mirror-agentminder-sdk.sh`: puts Broadcom's AgentMinder Python
  SDK wheel in the private package `ghcr.io/modern-apps-5/agentminder-sdk`,
  tagged with the build (`4.1.1.1673`) and the release (`4.1.1`). The SDK
  is not on public PyPI, and the workflow runner has no Docker and no
  lasting Broadcom registry token, so workflows pull the wheel from GitHub
  with `GITHUB_TOKEN`. Run it again with the new SDK when AgentMinder is
  upgraded. 4.1.1.1673 is pushed.

## 2026-10-27 (incident demo)

### Removed

- `incident/`, the earlier incident design on cluster `goad-store`. It was
  never applied, and `incident-demo/` replaced it (decision 39). Git
  history has it.

### Changed

- The AgentMinder sidecar (`mcp_bridge.py`, `run-sidecar.sh`) and its test
  moved to `incident-demo/tanzu-agents/sidecar/`. `push.py` reads them from
  there instead of from a checkout under `/tmp`.

## 2026-10-26 (gitops layout)

### Changed

- The developer's directories are `gitops/music-store-dev/app` and
  `gitops/music-store-dev/users-vm` again (decision 37). The Applications
  `music-store-dev-app` and `music-store-dev-vm` point there, and the
  Application `music-store` no longer sets `directory.recurse`. Run the
  platform engineer Terraform after the merge.
- The incident demo moved from `gitops/incident-demo` to `incident-demo`
  at the repository root. Argo CD does not sync it.
- `app/music-store` is described as the earlier shape. It is not deployed.
- `catalog-init` reads the `music_user` password from Secret Store through
  the Supervisor's vault injector, and sets it on every sync.
- `gitops/music-store` is a kustomization, so that its Application can
  patch in the namespace name.

### Added

- Secrets from GitHub to Secret Store to ESO (decision 38):
  `terraform/platform-engineer/secrets.tf` writes the KVs
  `music-store-catalog` and `music-store-chat` from the new GitHub secrets
  `MUSIC_STORE_DB_PASSWORD` and `MUSIC_STORE_CHAT_API_KEY`, and
  `music_store_chat` (URL and model) in `lab.auto.tfvars`.
- The ESO addon on the cluster `music-store`: `AddonInstall`
  `external-secrets` in `gitops/music-store` and the cluster label
  `addons.kubernetes.vmware.com/external-secrets: enabled`.
- `gitops/music-store-platform`, with the `ClusterSecretStore`
  `secret-store`, and its Application `music-store-platform`.
- `ExternalSecret`s `store-db` and `metal-oracle-model` in
  `gitops/music-store-dev/app`.

To roll out: add the two GitHub secrets, with a new database password
(the old one is in git history) and the current chat API key, then apply
the platform engineer Terraform. The next sync of `music-store` sets the
new password on the database, and the shop cannot reach the catalog
until ESO has written `store-db`. When ESO is running, delete the
hand-made Secrets `store-db` and `metal-oracle-model` in namespace
`music-store` of the cluster so that ESO can create its own, then restart
the storefront and chat Deployments.

### Removed

- The plain text password `music_password` from `catalog.yaml` and
  `app/music-store`.
- `gitops/music-store/app/backup/music-store-2026-10-22.json`, a live
  namespace snapshot with addresses.
- `store_password()` in `incident-demo/apply.py`, which nothing called,
  and the `store-db` and `metal-oracle-model` shapes from
  `incident-demo/secrets/templates.yaml`.

## 2026-10-26 (platform observability labels)

### Added

- The label `addons.kubernetes.vmware.com/platform-observability: enabled`
  on the clusters `music-store` (`gitops/music-store/cluster.yaml`),
  `agentminder` (`terraform/cloud-admin/org-config/agentminder.tf`) and
  `goad-store` (`incident/cluster/cluster.yaml`). The platform-observability
  Supervisor Service onboards labelled clusters to VCF Operations and
  installs the collectors. VKS already sets the helm-controller label the
  addon needs. `music-store` and `agentminder` were labelled by hand in
  the lab on 2026-10-26.

## 2026-10-20 (one-shot IAM blocks)

### Removed

- The `moved` and `removed` blocks in
  `terraform/cloud-admin/org-config/users.tf`. They were applied in the
  lab on 2026-10-20 (decision 36).

## 2026-10-20 (platform engineer group import)

### Added

- `terraform/cloud-admin/org-config/users.tf` imports the platform
  engineer group `ans-platform-engineer@set.lab` into the org
  (`terracurl_request.platform_engineer_group`, `POST
  /cloudapi/1.0.0/groups`, org role Organization User). It was added by
  hand before. TerraCurl's import only sets the ID, so the hand-made group
  was deleted and Terraform created it again, applied with `-target` on
  2026-10-20.

### Changed

- Platform engineers are the group, not users named one by one
  (decision 36). The group is admin of `default-project` and editor of
  `kro-authors`, through
  `kubectl_manifest.platform_engineer_group_project_role_binding`. The
  `kro-authors` binding moved there from `kro.tf` with a `moved` block.
- The Argo CD policy gives `role:admin` to `ans-platform-engineer@set.lab`
  instead of one named user.

### Removed

- The variable `platform_engineers`, the user imports, and the user role
  bindings in `default-project`. A `removed` block with `destroy = false`
  keeps the users in the org. The variable `kro_author_group` is now
  `platform_engineer_group`.

## 2026-10-20 (qwen endpoint name)

### Changed

- The ModelEndpoint `qwen` in `gitops/private-ai/pais.yaml` is now
  `qwen-14b-xlarge`: the model and the class are in the name. Neither can
  change on an existing endpoint, so a change to either one gives a new
  name, and Argo CD replaces the endpoint. `routingName` stays `qwen`.
  With `PruneLast=true`, the old endpoint is pruned only after the new one
  is Ready.
- PAIS allows two endpoints with the same `routingName`. The second
  one's InferenceGatewayRoute is `Routable: False`, reason `NameConflict`,
  and `qwen` keeps routing to the first. Tested 2026-10-20 in
  `private-ai`.
- The live `qwen` was created by hand on 2026-10-17 and has no Argo CD
  tracking-id, so Argo CD does not prune it. Delete it by hand once
  `qwen-14b-xlarge` is Ready.

## 2026-10-20 (live fixes from the agentic branch)

### Changed

These three changes were live from the branch `cursor/goad-agentic-5061`:
someone pointed the Applications `music-store` and `private-ai` at that
branch on the Supervisor, and it was not changed in git or Terraform. They
are now in git, so both Applications can follow `main` again.

- `gitops/music-store/catalog.yaml`: `catalog-init` grants `music_user`
  `USAGE, CREATE` on schema `public` and makes it the owner of the
  `albums` and `orders` tables and their sequences. On PostgreSQL 15 and
  later, `public` no longer grants CREATE by default, and `pgadmin` owned
  the tables.
- `gitops/music-store/cluster.yaml`: the workers are `best-effort-large`.
  The control plane stays `best-effort-medium`.
- `gitops/private-ai/pais.yaml`: the ModelEndpoint `qwen` serves Qwen 2.5
  Instruct 14B (Q4_K_M) on `best-effort-xlarge`, with 1Gi shared memory.
  The class cannot change on an existing endpoint, so moving from the 1.5B
  model means deleting the ModelEndpoint `qwen` and letting Argo CD create
  it again.

## 2026-10-19 (kro author project)

### Added

- The project `kro-authors`, in `terraform/cloud-admin/org-config/kro.tf`.
  The VCF SSO group `kro_author_group` (`ans-platform-engineer@set.lab`)
  has the project role `edit` in it, through a ProjectRoleBinding. The
  group must already be in the org.
- A small Supervisor Namespace `kro-authors-xxxxx` in that project, only so
  authors have a kubectl context.
- The outputs `kro_authors_project` and `kro_authors_namespace`.
- The goad org is listed in the multitenancy values of the kro Supervisor
  Service, with the project's uid. The vSphere admin sets this on the
  Supervisor, outside this repo.
- It needs a cloud admin apply of `org-config`. In the lab it was applied
  with `-target` for these resources only. The plan also shows an
  in-place change to the `machine_deployments` of
  `vcfa_vks_cluster.agentminder`. It is older drift of the containerd
  volumes override, and it was not applied. Decision 35 says why.

## 2026-10-16 (music store developer)

### Added

- The developer's part of the music store, in `gitops/music-store-dev/`.
  Two Applications, created by `terraform/platform-engineer/gitops.tf`:
  `music-store-dev-vm` syncs `users-vm/` into the `music-store`
  Supervisor Namespace, and `music-store-dev-app` syncs `app/` into the
  namespace `music-store` of the VKS cluster. Both retry (limit 10, 1m
  backoff, factor 2, maximum 10m), because they depend on the platform
  engineer's cluster and catalog.
- The Job `shop-endpoints` in `gitops/music-store-dev/users-vm/`. It
  writes the Endpoints `users-service` and `postgres-service` into the
  VKS cluster, from the users VM's load balancer address and the catalog's
  address. No address is in git.
- A ManagedEntity `music-store-cluster` in
  `terraform/platform-engineer/gitops.tf`, which registers the VKS cluster
  with Argo CD. It needs a platform engineer apply: the plan shows 3 to
  add, 0 to change, 0 to destroy.
- Decision 34 says why.

### Changed

- The users VM moved from `gitops/music-store/` to
  `gitops/music-store-dev/users-vm/`. The Application `music-store` now
  holds the VKS cluster and the catalog only.
- `app/music-store/kustomization.yml` lists the store, cart, orders, and
  traffic generator. The container database, container users, and chat
  are not listed. The script deploys chat to Tanzu with `cf push`.
- On merge, the Application `music-store` (`prune=true`) deletes the
  users VM, its VirtualMachineService `users-service`, and the Secret
  `music-users-bootstrap`. `music-store-dev-vm` makes them again after
  the platform engineer apply. The store was not in use yet, so the
  rebuild was accepted. Decision 34 says what a store in use would need.

## 2026-10-15 (AgentMinder CPU requests)

### Changed

- The `ssp` services of AgentMinder ask for 100m CPU each, not the chart's
  400m (1000m for `iarisk`), in `terraform/cloud-admin/agentminder`. With
  the chart's requests, `aigateway` and `iarisk` stayed Pending on two
  workers: "Insufficient cpu". The limits are unchanged. Decision 30 says
  why.

## 2026-10-15 (music store cluster)

### Added

- The music store's VKS cluster `music-store`, in
  `gitops/music-store/cluster.yaml`. Argo CD syncs it with the Application
  `music-store`. One control plane and two workers, Kubernetes
  v1.36.2+vmware.2. The containers in `app/music-store` are not deployed
  onto it by this Application. The 2026-10-16 entry does that.
- The `music-store` namespace limits are now 40000M CPU, 48Gi memory, and
  150Gi storage (`terraform/platform-engineer/variables.tf`), to fit the
  cluster. It needs a platform engineer apply. The plan shows an in-place
  change to the music-store namespace.
- The org content library `goad-images`, with the Ubuntu 24.04 cloud image
  `ubuntu-24.04-cloud`, in `terraform/platform-engineer/images.tf`. The
  library is attached to every namespace in the org. It needs a platform
  engineer apply. The first apply downloads about 570 MiB with `curl`, so
  the machine or runner needs internet access to cloud-images.ubuntu.com.
  The new lab value is `content_library_storage_policy`.

### Fixed

- The users VM in `gitops/music-store` never came up. The org had no VM
  image, and the className `best-effort-xsmall` is not offered by the org.
  The className is now `best-effort-small`, and the image comes from
  `images.tf`.

### Documents

- `docs/decisions.md`: decisions 32 (the cluster is gitops) and 33 (the
  org's VM image).

## 2026-10-15 (AgentMinder)

### Added

- `terraform/cloud-admin/agentminder`, a third cloud admin root (state
  `goad-cloud-admin-agentminder`). It installs AgentMinder with Helm on
  the VKS cluster that `org-config` made: `ingress-nginx` 4.15.1,
  `infra-ssp`, and `ssp` (chart version 4.1.1+1673). It is installed
  small: demo size, one Hazelcast member, `aigateway` and `mcpserver` on,
  the rest off. It reads `org-config`'s state, so on a machine also
  `export TF_HTTP_PASSWORD=<the state token>`. The hostname
  `agentminder.goad.gpu.set.lab` gets its DNS record from Avi: AKO
  serves the ingress controller's Service and puts the external-dns
  hostname on the virtual service.
- `terraform/cloud-admin/org-config`: the project `cloud-admin`, the
  Supervisor Namespace `agentminder-xxxxx` in it, and the VKS cluster
  `agentminder`. New inputs `region_name`, `zone_name`, `vpc_name`,
  `storage_class_name`, `service_engine_group_name`,
  `cloud_admin_project`, and `agentminder_cluster`. New outputs
  `cloud_admin_project`, `agentminder_namespace`, and
  `agentminder_cluster_name`.
- `.github/workflows/cloud-admin.yml`: a third job, `agentminder`, after
  `org-config`. New repository secrets `SSP_REGISTRY_USERNAME` and
  `SSP_REGISTRY_PASSWORD`.
- `terraform/cloud-admin/agentminder/README.md`.
- `docs/decisions.md`: decisions 29, 30, and 31.

### Changed

- The org's Service Engine Group `goad-se-group` moved from
  `terraform/platform-engineer` to `terraform/cloud-admin/org-config`.
  The AgentMinder namespace needs it, and the cloud admin runs first.
  A one-shot `import` block in `org-config` and `removed` blocks with
  `destroy = false` in `terraform/platform-engineer` moved it between
  states without deleting it. Both were applied in the lab and are gone
  from the code. Teardown order:
  platform engineer, `agentminder`, `org-config`, `org`. Decision 6 is
  amended.
- `README.md`, `docs/terraform-state.md`, `docs/execution-plan.md`, and
  the READMEs of `org-config` and `platform-engineer` follow the above.

## 2026-10-15

### Changed

- The cloud admin is now two Terraform roots, run in order.
  `terraform/cloud-admin/` moved to `terraform/cloud-admin/org/` (stage 1:
  creates the org; the state is still `goad-cloud-admin`). The new
  `terraform/cloud-admin/org-config/` is stage 2: it configures things
  inside the org (state `goad-cloud-admin-org-config`). Teammates move
  their ignored `backend.hcl` and `terraform.tfvars` into `org/`, run
  `terraform init -backend-config=backend.hcl` there again, and set up
  `org-config/` the same way. Teardown order: platform engineer, then
  `org-config`, then `org`.
- The org's one local user is now `cloud-admin`, an Organization
  Administrator, made by stage 1 with `cloud_admin_password`. The local
  user `platform-admin` is deleted. VCF Automation allows one local user
  for each org.
- `terraform/platform-engineer` logs in with `vcfa_api_token`, a user API
  token of `svc.platform_engineer@set.lab`, made by hand once in the UI.
  It is not a VCF Automation service account: a service account's session
  cannot manage other service accounts (403 `SERVICE_ACCOUNT_SIMPLE_VIEW`),
  and the Argo CD step in `argocd.tf` needs that.
- Argo CD: `role:admin` is now for one named user, not
  `platform-admin` (`terraform/platform-engineer/manifests/argocd.yaml`).
- `.github/workflows/cloud-admin.yml` has two jobs, `org` then
  `org-config`. `platform-engineer.yml` passes
  `PLATFORM_ENGINEER_VCFA_TOKEN` as `TF_VAR_vcfa_api_token`.
- `README.md`, `docs/terraform-state.md`, `docs/decisions.md`, and the
  READMEs of the roots follow all of the above.

### Added

- VCF SSO for the org, in stage 1. `oidc.tf` creates the org's OIDC client
  in the VCF Identity Broker through VCF Operations' internal, unsupported
  API (`/suite-api/internal/vidb/oauthclients`), then sets
  `vcfa_org_oidc`. People sign in with their AD account. New variables:
  `cloud_admin_username`, `cloud_admin_password`, `ops_password`,
  `ops_url`, `vidb_hostname`, and `vcf_sso`.
- `terraform/cloud-admin/org-config`: `users.tf` imports VCF SSO users
  into the org. Platform engineers (`platform_engineers`) get the org role
  Organization User and admin of the project `default-project`, through a
  ProjectRoleBinding. The AD service account
  `svc.platform_engineer@set.lab` is imported as Organization
  Administrator.
- `terraform/cloud-admin/org-config/README.md`.
- Repository secrets `CLOUD_ADMIN_PASSWORD`, `OPS_ADMIN_PASSWORD`, and
  `PLATFORM_ENGINEER_VCFA_TOKEN`.
- `docs/decisions.md`: decisions 26, 27, and 28.

### Removed

- The variables `org_admin_username` and `org_admin_password` of the cloud
  admin, and `vcfa_password` of the platform engineer.
- The repository secret `ORG_ADMIN_PASSWORD`. It stays until this change
  is merged, then it is deleted.

## 2026-10-12

### Fixed

- The runner's pods had about 250 MB of disk, and `terraform init` in a
  workflow failed with `no space left on device`. The fix is in
  supervisor-github-runner: a pod now asks for 4 GB, deleted with the
  pod. `runner_commit` in `terraform/runner` points at that commit. Both
  workflows then planned with no changes.

### Added

- `.github/workflows/cloud-admin.yml` and `platform-engineer.yml`: one
  workflow for each persona. Each runs its own Terraform root when a
  person starts it: a plan, and an apply if asked for, on `main` only.
  Nothing runs on a pull request or a push yet. Both run on the lab's
  self-hosted runner.
- `terraform/runner`: a third Terraform root, applied by hand, that
  builds that runner. The Supervisor Namespace `goad-runner`, made in
  vCenter, and in it the Secret and a Deployment of two replicas
  registered to the organization. Its state is `goad-runner` in Gitea.
- `scripts/create-github-app.py`: creates the GitHub App that the
  runner logs in with. Run by a person, once.
- `docs/decisions.md`: decision 25, why the runner is there.
- `README.md`: how to start a workflow. `docs/terraform-state.md`: the
  runner root's two secrets, and that the repository secrets in GitHub
  are one more copy of the shared values.

## 2026-10-09

### Added

- `README.md`: a diagram of the automation flow, from the cloud admin's
  Terraform to the Argo CD sync waves.

## 2026-10-08 later

### Added

- `gitops/music-store/users-vm.yaml`: the shop users service as a VM
  Service VM. Login `admin` / `admin`. Service name `users-service`.
  No namespace and no address.
- `gitops/music-store/catalog.yaml`: the shop catalog as a DSM
  `PostgresCluster`, a Service named `postgres-service`, and the Jobs
  that publish DSM's address and load the six albums.
- `terraform/platform-engineer`: a `music-store` namespace so Argo CD
  syncs `gitops/music-store/`.

### Changed

- `README.md`: a section for joining a demo that is already built.

- `terraform/*/backend.tf`: the state address and settings are now in
  git. `backend.hcl` holds only the token.

- `terraform/*/lab.auto.tfvars`: the lab values that are not secret are
  now in git. `terraform.tfvars` holds secrets only.

- `docs/terraform-state.md`, `README.md`: the deploy key,
  `terraform.tfvars`, and the password hash are shared by the team. The
  documents say so, and say what breaks when someone applies with their
  own.

- `docs/execution-plan.md` and `docs/walkthrough-script.md`: each has a
  dated note of what has changed since it was written. Their original
  text is kept.

- `app/music-store` chat sets `OPENAI_TLS_VERIFY=false` and documents
  the model secret. The secret is still not in git.

## 2026-10-08

### Added

- `terraform/cloud-admin`: the cloud admin's Terraform. It creates the
  org, its first organization administrator, the region quota, the org
  networking settings, and the regional networking setting on the
  region's Distributed VLAN Connection.
- `terraform/cloud-admin`: the org's DSM data service policy for
  PostgreSQL.
- `terraform/cloud-admin`: the Avi load balancer setting for the org,
  tenant managed.
- `terraform/cloud-admin`: a CPU and memory reservation in the org's
  region quota.
- `terraform/platform-engineer`: the platform engineer's Terraform. It
  creates the org's Avi Service Engine Group, the Supervisor Namespaces
  `platform` and `private-ai`, and the Argo CD instance.
- `terraform/platform-engineer`: the handoff to Argo CD. For each
  namespace other than `platform`, a `ManagedEntity` and one
  `Application` that syncs `gitops/<key>/`.
- `terraform/platform-engineer`: a read-only deploy key gives Argo CD
  access to this repository.
- `gitops/private-ai/postgres.yaml`: the DSM `PostgresCluster` for
  Private AI Services.
- `gitops/private-ai/pais.yaml`: Private AI Services and one model, Qwen
  2.5 1.5B on CPU.
- `terraform/platform-engineer/pais.tf`: the Secret with the Private AI
  Services administrator.
- `gitops/private-ai/database-service.yaml`: a fixed Service name for
  the Private AI database, and the Job that points it at the address DSM
  assigns. The address is no longer in git.
- `terraform/platform-engineer/manifests/argocd.yaml`: health checks for
  a DSM `PostgresCluster`, a `PAISConfiguration`, and a `ModelEndpoint`.
  Argo CD shows each as progressing until its `Ready` condition is true.
- `gitops/private-ai/`: sync waves. Database and its Service, then the
  Job that points the Service at the database, then Private AI Services,
  then the model.

### Fixed

- `terraform/platform-engineer`: adding or resizing a namespace made the
  plan fail with "dial tcp 127.0.0.1:80: connection refused". Namespace
  names are now read through one local value, so the kubeconfig lookups
  are not put off until apply.
- `gitops/private-ai/postgres.yaml`: the VM class is `best-effort-large`.
  DSM refuses a class under 4 CPU for PostgreSQL.

### Changed

- Terraform state for both roots moved from local files to the lab's
  Gitea, through the `http` backend. `backend.hcl.example` shows the
  settings, and `docs/terraform-state.md` the setup.

- `README.md`: a quickstart from an empty org to a served model, the
  repository layout, and teardown.
- The repository moved from the lab git server to
  `github.com/modern-apps-5/the-goad`. History was kept.

### Not done yet

- OIDC for the org (`terraform/cloud-admin/oidc.tf`) is written and not
  tested. No identity provider is chosen.
- The embeddings model is not in `gitops/` yet. Only Qwen is.
- No inference request has been sent to Qwen yet.
- The quickstart in `README.md` has not been run from top to bottom, and
  a full teardown has not been tested since Private AI Services was
  added.
- Security admin, developer, and the IT Ops agents are not started.
- The store, cart, orders, and chat containers are not deployed by
  Argo CD yet. The users VM and the catalog are.
- `docs/walkthrough-script.md` is not rewritten. It now lists where it
  differs from what is built.
