# Jenkins with the Pipeline plugin and the Docker CLI (it talks to the host Docker through the mounted socket).
FROM jenkins/jenkins:2.541.3-lts-jdk17
USER root
RUN curl -fsSL https://download.docker.com/linux/static/stable/x86_64/docker-27.4.1.tgz | tar -xz -C /usr/local/bin --strip-components=1 docker/docker
USER jenkins
RUN jenkins-plugin-cli --plugins workflow-aggregator
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
COPY init.groovy.d/ /usr/share/jenkins/ref/init.groovy.d/
