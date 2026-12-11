# syntax=docker/dockerfile:1.7
# Install Node.js standard Alpine LTS image (Node 22 LTS)
FROM node:22-alpine AS builder

# Set working directory inside container
WORKDIR /app

# Alpine dependencies needed for native modules (sharp, canvas, etc.)
RUN apk add --no-cache libc6-compat python3 make g++

# Copy package dependencies first to leverage Docker layer caching
COPY package.json package-lock.json ./

# Ensure Prisma schema directory is present in image before install/build steps.
COPY prisma ./prisma/

# Install production dependencies with npm
RUN npm ci --omit=dev

# Copy all source code
COPY . .

# Multi-stage build for a smaller production image
FROM node:22-alpine

# Set non-root user for security
RUN addgroup -S nodeapp && adduser -S nodeuser -G nodeapp
WORKDIR /app

# Ensure UTF-8 output in container logs.
ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

# Install PM2 globally into the clean production image
RUN npm install -g pm2

# Copy stripped dependencies and src code from builder
COPY --from=builder /app ./

# Create logs directory for PM2 (must exist before chown)
RUN mkdir -p /app/logs

# Change ownership
RUN chown -R nodeuser:nodeapp /app

# Switch to the non-root user
USER nodeuser

# Expose API port
EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
    CMD node -e "fetch('http://127.0.0.1:5000/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

# Start server using PM2 cluster mode
CMD ["pm2-runtime", "ecosystem.config.js", "--env", "production"]
