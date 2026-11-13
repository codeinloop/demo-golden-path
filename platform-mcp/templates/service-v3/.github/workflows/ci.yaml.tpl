name: ci
on: [pull_request, push]
jobs:
  golden-path:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Testes
        run: make test
      - name: Validar manifests contra políticas da plataforma
        run: kyverno apply ../../policies/ --resource k8s/
      - name: Build e push (imagem base aprovada)
        run: echo "build {{name}} -> registry.demo.internal/{{team}}/{{name}}"
