# telco-5g-gitops

[![CI](https://github.com/ashirKhan007/telco-5g-gitops/actions/workflows/ci.yml/badge.svg)](https://github.com/ashirKhan007/telco-5g-gitops/actions/workflows/ci.yml)

A 5G mobile core on Kubernetes, deployed by Argo CD, monitored by Prometheus and Grafana, and broken on purpose in CI to see what really recovers.

On every push to `main`, CI builds the platform in five fresh clusters, registers two simulated phones, checks that one reaches the internet through the 5G core, then breaks one thing in each cluster and measures the result.

![Grafana dashboard with one radio tower and two phones connected](docs/dashboard-healthy.png)

## What happens when something breaks

| Failure | New pod ready | Phone already online | New phone can connect |
|---|---|---|---|
| UPF pod killed (user traffic) | 6s, 6s, 6s | **did not return in 120s** | yes |
| AMF pod killed (registration) | 6s, 6s, 6s | no interruption | **only after the radio tower restarts** |
| SMF pod killed (sessions) | 6s, 6s, 5s | no interruption | yes |
| AMF scaled to zero by hand, restored by Argo CD | 6s, 5s, 6s | no interruption | **only after the radio tower restarts** |

The three times come from three CI runs ([1](https://github.com/ashirKhan007/telco-5g-gitops/actions/runs/51607719202), [2](https://github.com/ashirKhan007/telco-5g-gitops/actions/runs/51609407307), [3](https://github.com/ashirKhan007/telco-5g-gitops/actions/runs/51619119381)). The other columns were the same in all three. "New phone" means the simulated phones were restarted after the failure.

**A ready pod is not a recovered service.** Kubernetes replaced every pod in about 6 seconds, yet after a UPF failure the connected phone stayed offline for the full 2 minutes of the test. Pod health alone would have missed that, so the drills measure real traffic from the phone.

The fifth drill releases a pod with a wrong image. An alert fires and [kube-triage](https://github.com/ashirKhan007/kube-triage) names the cause with no human action, 92, 116 and 113 seconds after the pod was created. The phones stay connected:

![The same dashboard with one broken pod, one alert and the cause found by kube-triage](docs/dashboard-broken-release.png)

## How it works

```mermaid
flowchart LR
  Git[This repository] --> Argo[Argo CD]
  Argo --> Core[Open5GS 5G core]
  Argo --> Radio[UERANSIM tower and 2 phones]
  Argo --> Mon[Prometheus, Alertmanager, Grafana]
  Argo --> Triage[kube-triage]
  Radio <--> Core
  Core -- metrics --> Mon
  Mon -- alert --> Triage
```

- `bootstrap.yaml` is the only thing applied by hand. Argo CD installs the rest from `apps/` and undoes manual changes.
- `values/` holds the chart settings, `observability/` the alerts and the dashboard, `scripts/` the checks and drills.
- `Jenkinsfile` runs the same fast checks as a Jenkins gate. Its test confirms that a good commit passes and a broken manifest fails.

## Problems found on the way

- **Argo CD stayed on Progressing with every Deployment ready.** The web UI chart creates an Ingress. This cluster has no ingress controller, so the Ingress never got an address and Argo CD kept waiting. Giving it an address made the app Healthy within 10 seconds, which confirmed the cause. The Ingress is now off.
- **Phones were rejected at startup.** They could start before their subscriber records existed. Argo CD sync waves now start them after the core is healthy, and the dashboard shows no rejected registrations.
- **MongoDB 8 crashed on newer CI runners.** It fails on Linux kernels 6.19 to 7.0.13 (SERVER-121912), so CI uses `ubuntu-22.04`.
- **The phone check read the wrong pod.** During a restart, `kubectl logs deployment/...` picked the old pod that was shutting down. The scripts now wait until it is gone.

## Run it

You need Docker, [kind](https://kind.sigs.k8s.io), kubectl and jq, and a Linux kernel that MongoDB 8 supports.

```bash
kind create cluster
bash scripts/up.sh
bash scripts/verify.sh
bash scripts/drills.sh upf   # or amf, smf, drift, triage
```

## Limits

This is a lab, not a production network. It runs on one node with simulated radio, and the subscriber keys are public examples. MongoDB has no persistent storage. The UPF and AMF gaps in the table are not solved.

## Credits

The 5G core and its Helm charts come from [Gradiant/5g-charts](https://github.com/Gradiant/5g-charts) and [Open5GS](https://github.com/open5gs/open5gs). The simulated radio and phones come from [UERANSIM](https://github.com/aligungr/UERANSIM). This repository adds the GitOps, monitoring and failure testing around them.

Built with AI-assisted development.
