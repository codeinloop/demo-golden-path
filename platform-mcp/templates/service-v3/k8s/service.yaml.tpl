apiVersion: v1
kind: Service
metadata:
  name: {{name}}
  labels:
    app: {{name}}
    owner: {{owner}}
    team: {{team}}
spec:
  selector:
    app: {{name}}
  ports:
    - port: 80
      targetPort: {{port}}
