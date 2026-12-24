// Runs the same checks as GitHub Actions on every branch, so a bad change is red before it is merged.
// Argo CD deploys only what is on main.
pipeline {
  agent any
  options {
    timeout(time: 10, unit: 'MINUTES')
    disableConcurrentBuilds(abortPrevious: true)
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }
  stages {
    stage('Validate') {
      steps {
        // validate.sh mounts its temporary folder into a container. The Docker daemon runs on the host,
        // so the folder must have the same path there. /tmp/jenkins-validate is mounted at that path.
        sh '''#!/usr/bin/env bash
          set -euo pipefail
          TMPDIR=$(mktemp -d /tmp/jenkins-validate/build.XXXXXX)
          export TMPDIR
          trap 'rm -rf "$TMPDIR"' EXIT
          bash scripts/validate.sh 2>&1 | tee "$TMPDIR/log"
          # An empty mount would pass with 0 resources, so require at least one.
          grep -Eq '^Summary: [1-9]' "$TMPDIR/log" || { echo "No manifests were checked"; exit 1; }
        '''
      }
    }
  }
}
