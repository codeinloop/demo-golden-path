apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{name}}
  labels:
    app: {{name}}
    owner: {{owner}}
    team: {{team}}
    tier: {{tier}}
    golden-path: service-v3
spec:
  replicas: 1
  selector:
    matchLabels:
      app: {{name}}
  template:
    metadata:
      labels:
        app: {{name}}
        owner: {{owner}}
        team: {{team}}
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "{{port}}"
    spec:
      securityContext:
        runAsNonRoot: true
        runAsUser: 10001
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: app
          # Imagem base aprovada pela plataforma; o serviço real seria registry.demo.internal/{{team}}/{{name}}
          image: ghcr.io/nginxinc/nginx-unprivileged:1.27-alpine
          ports:
            - containerPort: {{port}}
          resources:
            requests: { cpu: "50m", memory: "64Mi" }
            limits:   { cpu: "250m", memory: "128Mi" }
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: false
            capabilities: { drop: ["ALL"] }
          livenessProbe:
            httpGet: { path: /, port: {{port}} }
          readinessProbe:
            httpGet: { path: /, port: {{port}} }
