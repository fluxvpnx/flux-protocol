# Protocolo Flux · Flux Protocol

[Português](#português) · [English](#english)

## Português

O **Protocolo Flux** reúne Flux Binary, Flux Xhttp e Flux Dnstt em um menu para servidores Linux. Os três executáveis são estáticos e estão disponíveis para x86_64 (x86-64-v2) e arm64.

### Instalação e atualização

Em um terminal **root** com systemd, Bash, curl, OpenSSL, tar, flock, awk, coreutils e certificados CA, execute

```bash
curl -fsSL https://raw.githubusercontent.com/fluxvpnx/flux-protocol/refs/heads/main/install.sh | bash
```

Escolha português, inglês ou espanhol. Sem terminal, use `FLUX_LANGUAGE=pt bash` após o pipe ou mantenha o idioma salvo. O instalador verifica os SHA-256, salva uma cópia da instalação e reinicia os serviços Flux que estavam ativos. Se encontrar uma instalação do Ztun, migra as portas, os certificados e as configurações, e arquiva os arquivos antigos. O serviço independente `slowdns.service` fica intacto. Proteja o diretório de backup impresso na instalação. Ele pode conter chaves privadas.

Execute `flux` para abrir o menu em qualquer idioma. Use `NO_COLOR=1 flux` para desativar as cores. O provisionamento automático de domínio DNS usa saída HTTPS para `api.ipify.org`.

| Opção | Configuração |
|---|---|
| 1 · Flux Binary | Abra uma porta TCP. Ative DTunnel BHTTP ou proxy SSH se necessário. Os padrões são status HTTP `Flux` e SSH local 22. |
| 2 · Flux Xhttp | Escolha HTTP ou HTTPS e, opcionalmente, DTunnel XHTTP. O SSH local usa a porta 22 por padrão. |
| 3 · Flux Dnstt | Na instalação nova, nada é iniciado nem nenhum domínio é criado automaticamente. Quando você abrir a primeira porta em **Abrir porta** (escolhendo `UDP`, `TCP`, `HTTP`, `DoH`, `DoH3`, `DoT` ou `DoQ` e a porta), se ainda não houver domínio configurado, o menu cria um domínio automático exclusivo (`*.fdns.lat`, sem Cloudflare nem chave pública) ou aceita seu domínio próprio e inicia o serviço apenas nas portas escolhidas. Você pode abrir vários protocolos/portas simultaneamente e fechá-los individualmente em **Fechar porta**. A tela principal exibe `Domínio` e a tabela de portas abertas; para o modo tradicional, acesse `Dados Legacy` (`Porta SSH` e `DNS Key`). |
| 4–7 | Controle o Flux Core, veja as conexões ativas e as informações de instalação ou altere o idioma. |

O Core usa contas locais do Linux. Libere somente as portas necessárias no firewall. Para DTunnel, verifique o dispositivo TUN, o encaminhamento IPv4 e o NAT. O instalador gera um certificado autoassinado local para HTTPS se não existir um par. Para usar um certificado confiável, instale `cert.pem` e `key.pem` em `/etc/flux-protocol` e reinicie o Core.

Para DNS público, delegue a zona do túnel a um servidor de nomes que aponte para a VPS e disponibilize UDP 53. Para testar outra porta, use um cliente com suporte a porta personalizada. Confirme a porta real do SSH. Se regenerar as chaves, atualize os clientes.

### Exemplos de CLI

Ajuste as portas e substitua o domínio de exemplo antes de executar.

```bash
flux help
flux version
flux start
flux open-binary 8081 --no-dtunnel --ssh-proxy --status Flux --proxy-port 22
flux open-port 8080 http --no-dtunnel
flux open-port 8443 https --dtunnel --proxy-port 22
flux connections
flux status
flux close-port 8080
flux restart
flux stop
flux dnstt provision
flux dnstt deprovision
flux dnstt open-port 53 udp --domain ns.example.com
flux dnstt open-port 443 doh
flux dnstt open-port 853 dot
flux dnstt close-port 853 dot
flux dnstt pubkey
flux dnstt status
flux dnstt logs
flux dnstt restart
flux dnstt stop
```

### Serviços e arquivos

| Componente | Caminho |
|---|---|
| flux-protocol.service | `/opt/flux-protocol/flux-protocol` |
| flux-dnstt.service | `/opt/flux-protocol/flux-dnstt` |
| Menu | `/usr/local/bin/flux` → `/opt/flux-protocol/menu` |
| Portas e configuração DNS | `/etc/flux-protocol/ports.json`, `/etc/flux-protocol/dnstt.env` |
| Chave pública | `/opt/flux-protocol/dnstt-server.pub` |
| Chave privada, nunca compartilhe | `/opt/flux-protocol/dnstt-server.key` |

## English

**Flux Protocol** combines Flux Binary, Flux Xhttp and Flux Dnstt in a single Linux server menu. Static executables are provided for x86_64 (x86-64-v2) and arm64.

### Install or update

Run as **root** on Linux with systemd, Bash, curl, OpenSSL, tar, flock, awk, coreutils and a current CA bundle.

```bash
curl -fsSL https://raw.githubusercontent.com/fluxvpnx/flux-protocol/refs/heads/main/install.sh | bash
```

Select English, Portuguese or Spanish. For unattended setup, pipe to `FLUX_LANGUAGE=en bash`. The installer verifies SHA-256 checksums, backs up the existing installation and restarts previously active Flux services. If it finds Ztun, it migrates ports, certificates and settings and archives the old files. It leaves the separate `slowdns.service` untouched. Protect the printed backup location because it may contain private keys.

Run `flux` to open the menu in any language. Use `NO_COLOR=1 flux` to turn off colors. Automatic DNS domain provisioning uses outbound HTTPS to `api.ipify.org`.

1. **Flux Binary** opens a TCP port with optional DTunnel BHTTP and SSH proxy support. The default HTTP status text is `Flux`. Local SSH defaults to 22.
2. **Flux Xhttp** opens an HTTP or HTTPS port with optional DTunnel XHTTP. Local SSH defaults to 22.
3. **Flux Dnstt** does not create any domain or start any service on fresh installs. When you open the first port via **Open port** (picking `UDP`, `TCP`, `HTTP`, `DoH`, `DoH3`, `DoT` or `DoQ` and any port), if no domain is configured yet, it provisions an exclusive `*.fdns.lat` NS domain automatically (or accepts your custom domain) and starts only the selected port(s). Any combination of protocols and ports can run simultaneously and be closed individually via **Close port**. The main screen shows `Domain` and the open ports table, while `SSH port` and `DNS Key` stay in `Dados Legacy`.
4. **Options 4–7** control Flux Core, display active connections and installation details, and select the language.

See the [CLI examples](#exemplos-de-cli) and [file locations](#serviços-e-arquivos) above. Replace example domains and ports before use. For public DNS, delegate the tunnel zone to a nameserver pointing at the VPS and provide UDP 53. Custom ports require compatible clients or forwarding. Verify the local SSH port. Never share `dnstt-server.key`.

Core uses local Linux accounts. Allow the required ports in your firewall. Check TUN, IPv4 forwarding and NAT for DTunnel. The installer generates a local self-signed HTTPS certificate when no certificate pair exists. To use a trusted certificate, replace `/etc/flux-protocol/cert.pem` and `/etc/flux-protocol/key.pem`, then restart Core.
