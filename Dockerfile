# ---------- stage 1: compile the C program ----------
FROM alpine:3.20 AS build
RUN apk add --no-cache gcc musl-dev
WORKDIR /src
COPY commute.c .
# -static: the binary needs no libraries, so the final image can be empty
RUN gcc -O2 -Wall -Wextra -static -o commute commute.c -lm

# ---------- stage 2: tiny runtime image ----------
FROM scratch
ARG VERSION=1.0
LABEL version="${VERSION}" \
      description="Bremen commute comparer: walk vs bike vs tram"
COPY --from=build /src/commute /commute
ENTRYPOINT ["/commute"]
