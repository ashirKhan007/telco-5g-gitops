# telco-5g-gitops

A 5G mobile core on Kubernetes, deployed by Argo CD, monitored by Prometheus, and broken on purpose in CI. Work in progress.

The 5G core and its Helm charts come from [Gradiant/5g-charts](https://github.com/Gradiant/5g-charts) and [Open5GS](https://github.com/open5gs/open5gs). The simulated phones come from [UERANSIM](https://github.com/aligungr/UERANSIM). This repository adds the GitOps, monitoring and failure testing around them.

Built with AI-assisted development.
