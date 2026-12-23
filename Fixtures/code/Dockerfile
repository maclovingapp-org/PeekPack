# Builds the proofing service
FROM swift:6.0 AS build
WORKDIR /src
COPY . .
RUN swift build -c release

FROM ubuntu:24.04
COPY --from=build /src/.build/release/proof /usr/local/bin/proof
ENV PROOF_PORT=8080
EXPOSE 8080
CMD ["proof", "--port", "8080"]
