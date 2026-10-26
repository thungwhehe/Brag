# syntax=docker/dockerfile:1
# Build và chạy Backend hoàn toàn trong Docker: máy chỉ cần cài Docker.

# ---------- Giai đoạn 1: build file jar bằng JDK 21 ----------
FROM eclipse-temurin:21-jdk AS build
WORKDIR /workspace

# Chép file cấu hình Gradle trước để Docker cache phần tải thư viện
COPY gradlew settings.gradle build.gradle ./
COPY gradle gradle
RUN chmod +x gradlew
RUN --mount=type=cache,target=/root/.gradle ./gradlew --no-daemon dependencies > /dev/null

# Chép mã nguồn rồi build. Test chạy trên CI, không chạy ở đây cho nhanh.
COPY src src
RUN --mount=type=cache,target=/root/.gradle ./gradlew --no-daemon bootJar -x test \
 && find build/libs -name '*.jar' ! -name '*-plain.jar' -exec cp {} app.jar \;

# ---------- Giai đoạn 2: image chạy, chỉ có JRE 21 ----------
FROM eclipse-temurin:21-jre
WORKDIR /app
RUN groupadd --system brag && useradd --system --gid brag brag
COPY --from=build /workspace/app.jar app.jar
USER brag
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
