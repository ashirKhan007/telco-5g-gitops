# Jenkins with the tools scripts/validate.sh needs. Run it from the repo root on Linux:
#   docker build -t telco-jenkins jenkins
#   mkdir -m 1777 /tmp/jenkins-validate
#   docker run -d --name jenkins -p 127.0.0.1:8080:8080 -e JENKINS_ADMIN_PASSWORD \
#     -v jenkins_home:/var/jenkins_home -v /tmp/jenkins-validate:/tmp/jenkins-validate \
#     -v /var/run/docker.sock:/var/run/docker.sock --group-add "$(stat -c %g /var/run/docker.sock)" telco-jenkins
# The Docker socket gives Jenkins root on the host. Only build branches from people you trust.
FROM docker:29.10.2-cli AS docker
# Same shellcheck version as the GitHub runner, so both give the same answer.
FROM koalaman/shellcheck:v0.9.0 AS shellcheck

FROM jenkins/jenkins:2.580.3-lts-jdk21
COPY --from=docker /usr/local/bin/docker /usr/local/bin/docker
COPY --from=shellcheck /bin/shellcheck /usr/local/bin/shellcheck
USER root
RUN curl -fsSLo /tmp/helm.tgz https://get.helm.sh/helm-v3.22.2-linux-amd64.tar.gz \
 && echo "ceb5ab7ba9f8e973a79c23fe68b5932dbf4f943cb2de0679aaf54e68794a9ffd  /tmp/helm.tgz" | sha256sum -c - \
 && tar -xzf /tmp/helm.tgz -C /usr/local/bin --strip-components=1 linux-amd64/helm \
 && rm /tmp/helm.tgz
USER jenkins
COPY plugins.txt /usr/share/jenkins/plugins.txt
RUN jenkins-plugin-cli --latest=false --plugin-file /usr/share/jenkins/plugins.txt
COPY casc.yaml /usr/share/jenkins/casc.yaml
ENV CASC_JENKINS_CONFIG=/usr/share/jenkins/casc.yaml JAVA_OPTS=-Djenkins.install.runSetupWizard=false
# Refuse to start without an admin password.
ENTRYPOINT ["/usr/bin/tini", "--", "bash", "-c", ": \"${JENKINS_ADMIN_PASSWORD:?must be set}\"; exec /usr/local/bin/jenkins.sh \"$@\"", "jenkins"]
