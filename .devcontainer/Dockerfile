# Linux/amd64 matches the project's Android build runner.
FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

ARG FLUTTER_VERSION=3.50.1
ARG FLUTTER_COMMIT=ae9b586f34a8443573f82ef57c3bf914a908cbf7
ARG ANDROID_TOOLS_BUILD=15859902
ARG ANDROID_TOOLS_SHA256=4e4c464f145a7512b57d088ac6c278c03c9eea610886b35a5e0804e74eedf583

ENV FLUTTER_ROOT=/opt/flutter \
    ANDROID_HOME=/opt/android-sdk \
    JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
    FLUTTER_SUPPRESS_ANALYTICS=true
ENV PATH="/opt/flutter/bin:/opt/android-sdk/platform-tools:/opt/android-sdk/cmdline-tools/latest/bin:/usr/lib/jvm/java-17-openjdk-amd64/bin:${PATH}"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl git libgl1 libglu1-mesa libgtk-3-0t64 \
        openjdk-17-jdk-headless python3 unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/* \
    && install -d -o vscode -g vscode "$FLUTTER_ROOT" "$ANDROID_HOME" \
    && curl --fail --show-error --silent --location --retry 3 \
        "https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_TOOLS_BUILD}_latest.zip" \
        --output /tmp/android-tools.zip \
    && echo "$ANDROID_TOOLS_SHA256  /tmp/android-tools.zip" | sha256sum --check \
    && unzip -q /tmp/android-tools.zip -d /tmp/android-tools \
    && mkdir -p "$ANDROID_HOME/cmdline-tools" \
    && mv /tmp/android-tools/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest" \
    && chown -R vscode:vscode "$ANDROID_HOME" \
    && rm -rf /tmp/android-tools /tmp/android-tools.zip

USER vscode
# Build inside the isolated SDK image. Emulators/system images are not installed.
RUN yes | sdkmanager --licenses >/dev/null \
    && sdkmanager --install platform-tools "platforms;android-35" "platforms;android-36" \
        "build-tools;36.0.0" "ndk;28.2.13676358" "cmake;3.22.1" \
    && adb version

RUN git init --quiet "$FLUTTER_ROOT" \
    && git -C "$FLUTTER_ROOT" fetch --quiet --depth=1 https://github.com/flutter/flutter.git \
        "refs/tags/$FLUTTER_VERSION:refs/tags/$FLUTTER_VERSION" \
    && git -C "$FLUTTER_ROOT" checkout --quiet --detach "refs/tags/$FLUTTER_VERSION" \
    && test "$(git -C "$FLUTTER_ROOT" rev-parse HEAD)" = "$FLUTTER_COMMIT" \
    && flutter precache --android --web \
    && flutter --version
