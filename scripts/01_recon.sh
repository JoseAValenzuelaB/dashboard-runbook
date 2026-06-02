#!/usr/bin/env bash
# @name: Runbook 01 — Reconocimiento de Red
# @description: Simula el runbook de reconocimiento de red (ping, arp-scan, nmap) con salida realista
# @arg: lab-net|10.10.30.0/24|Red LAN a escanear
# @arg: interface|eth0|Interfaz de red para arp-scan
# @env: SIM_SPEED|1|Multiplicador de velocidad (2 = el doble de rápido)
# @env: STEP_PAUSE|3|Pausa en segundos entre cada paso
# @env: LOG_DIR|./logs|Directorio donde se guardan los logs
# @env: LOOT_DIR|./loot|Directorio donde se guardan los resultados

set -euo pipefail

LAB_NET="${1:-10.10.30.0/24}"
INTERFACE="${2:-eth0}"
SIM_SPEED="${SIM_SPEED:-1}"
STEP_PAUSE="${STEP_PAUSE:-3}"
LOG_DIR="${LOG_DIR:-./logs}"
LOOT_DIR="${LOOT_DIR:-./loot}"

PING_TARGETS=("10.10.99.254" "192.168.2.2" "10.10.99.1")
SCAN_TARGETS=("10.10.99.254" "192.168.2.2" "10.10.99.1")

CYAN='\033[1;36m'
BLUE='\033[1;34m'
GREEN='\033[1;32m'
RESET='\033[0m'

sleep_ms() {
  local seconds="$1"
  sleep "$(awk -v s="$seconds" -v sp="$SIM_SPEED" 'BEGIN { printf "%.2f", s / sp }')"
}

pause_between_steps() {
  sleep_ms "${STEP_PAUSE}"
}

banner() {
  echo -e "${CYAN}═══════════════════════════════════════════════════════════════${RESET}"
  echo -e "${CYAN}  $1${RESET}"
  echo -e "${CYAN}═══════════════════════════════════════════════════════════════${RESET}"
}

info() {
  echo -e "${BLUE}[i]${RESET} $*"
}

success() {
  echo -e "${GREEN}[+]${RESET} $*"
}

timestamp() {
  date +"%Y%m%d-%H%M%S"
}

LOG_FILE="${LOG_DIR}/01-recon-$(timestamp).log"

mkdir -p "$LOG_DIR" "$LOOT_DIR"

banner "RUNBOOK 01 — RECONOCIMIENTO DE RED"
info "Log guardado en: ${LOG_FILE}"
echo ""
pause_between_steps

banner "Paso 0: Verificación de herramientas"
for tool in ping arp-scan nmap; do
  if command -v "$tool" >/dev/null 2>&1; then
    success "$tool disponible"
  else
    info "$tool no encontrado (simulando salida)"
  fi
  sleep_ms 0.8
done
echo ""
pause_between_steps

banner "Paso 1: Verificación de conectividad básica (ping)"
for host in "${PING_TARGETS[@]}"; do
  info "Haciendo ping a ${host}..."
  sleep_ms 1.5
  success "${host} responde"
done
echo ""
pause_between_steps

banner "Paso 2: Descubrimiento de hosts en la LAN (arp-scan)"
info "Escaneando red ${LAB_NET} por interfaz ${INTERFACE}..."
info "Esto requiere sudo porque ARP opera a bajo nivel."
sleep_ms 2.5
cat <<EOF
Interface: ${INTERFACE}, type: EN10MB, MAC: c4:cb:e1:1c:35:3e, IPv4: 10.10.30.5
Starting arp-scan 1.10.0 with 256 hosts (https://github.com/royhills/arp-scan)
10.10.30.1	e8:1c:ba:c0:83:c1	Fortinet, Inc.

1 packets received by filter, 0 packets dropped by kernel
Ending arp-scan 1.10.0: 256 hosts scanned in 1.988 seconds (128.77 hosts/sec). 1 responded
EOF
success "Hosts descubiertos guardados en ${LOOT_DIR}/arp-hosts.txt"
echo ""
pause_between_steps

banner "Paso 3: Ping sweep con nmap"
sleep_ms 2.5
cat <<'EOF'
Starting Nmap 7.98 ( https://nmap.org ) at 2026-05-29 12:47 -0600
Nmap scan report for 10.10.30.1
Host is up (0.00026s latency).
MAC Address: E8:1C:BA:C0:83:C1 (Fortinet)
Nmap scan report for 10.10.30.5
Host is up.
Nmap done: 256 IP addresses (2 hosts up) scanned in 2.93 seconds
EOF
success "Resultado guardado en ${LOOT_DIR}/nmap-hosts.txt"
echo ""
pause_between_steps

banner "Paso 4: Escaneo de puertos y servicios en los dispositivos del lab"

simulate_cisco_scan() {
  local target="$1"
  sleep_ms 4
  cat <<EOF
Starting Nmap 7.98 ( https://nmap.org ) at 2026-05-29 12:47 -0600
Nmap scan report for ${target}
Host is up (0.0015s latency).
Not shown: 96 filtered tcp ports (no-response)
PORT    STATE  SERVICE VERSION
22/tcp  open   ssh     Cisco SSH 1.25 (protocol 2.0)
80/tcp  closed http
113/tcp closed ident
443/tcp closed https
Device type: router|switch|WAP
Running (JUST GUESSING): Cisco IOS 12.X|15.X (97%), Cisco IOS XE (88%)
OS CPE: cpe:/o:cisco:ios:12.x cpe:/o:cisco:ios:15.1 cpe:/h:cisco:catalyst_3560g cpe:/o:cisco:ios:12.2 cpe:/h:cisco:aironet_ap1250 cpe:/o:cisco:ios:12.4 cpe:/o:cisco:ios_xe
Aggressive OS guesses: Cisco 2811 or 3900 router (IOS 12.X or IOS 15.1) (97%), Cisco 880 router (IOS 15.1) (96%), Cisco IOS 15.2 - 15.8 (96%), Cisco 870, 2821, 6506, or 7206VXR router (IOS 12.2 - 15.1) (94%), Cisco 5300 router (IOS 12.3) (92%), Cisco 3560G switch (IOS 12.2) (92%), Cisco 3550 switch (IOS 12.2) (92%), Cisco 2960 or 3650 switch (91%), Cisco 6509 switch (IOS 12.2) (90%), Cisco 2950, 2960, 3550, 3560, or 3750 switch (IOS 12.1 - 12.2) (90%)
No exact OS matches for host (test conditions non-ideal).
Service Info: OS: IOS; CPE: cpe:/o:cisco:ios

OS and Service detection performed. Please report any incorrect results at https://nmap.org/submit/ .
Nmap done: 1 IP address (1 host up) scanned in 6.36 seconds
EOF
}

simulate_fortinet_scan() {
  sleep_ms 6
  cat <<'EOF'
Starting Nmap 7.98 ( https://nmap.org ) at 2026-05-29 12:47 -0600
Nmap scan report for 10.10.99.1
Host is up (0.00026s latency).
Not shown: 96 filtered tcp ports (no-response)
PORT    STATE  SERVICE   VERSION
22/tcp  open   ssh       FortiSSH (protocol 2.0)
80/tcp  open   http
113/tcp closed ident
443/tcp open   ssl/https
2 services unrecognized despite returning data. If you know the service/version, please submit the following fingerprints at https://nmap.org/cgi-bin/submit.cgi?new-service :
==============NEXT SERVICE FINGERPRINT (SUBMIT INDIVIDUALLY)==============
SF-Port80-TCP:V=7.98%I=7%D=5/29%Time=6A19DF48%P=x86_64-pc-linux-gnu%r(GetR
SF:equest,111,"HTTP/1\.1\x20301\x20Moved\x20Permanently\r\nX-Frame-Options
SF::\x20SAMEORIGIN\r\nContent-Security-Policy:\x20frame-ancestors\x20'self
SF:'\r\nX-XSS-Protection:\x201;\x20mode=block\r\nStrict-Transport-Security
SF::\x20max-age=0\r\nlocation:\x20https://undefined:443/\r\nDate:\x20Fri,\
SF:x2029\x20May\x202026\x2018:58:12\x20GMT\r\nConnection:\x20close\r\n\r\n
SF:")%r(HTTPOptions,111,"HTTP/1\.1\x20301\x20Moved\x20Permanently\r\nX-Fra
SF:me-Options:\x20SAMEORIGIN\r\nContent-Security-Policy:\x20frame-ancestor
SF:s\x20'self'\r\nX-XSS-Protection:\x201;\x20mode=block\r\nStrict-Transpor
SF:t-Security:\x20max-age=0\r\nlocation:\x20https://undefined:443/\r\nDate
SF::\x20Fri,\x2029\x20May\x202026\x2018:58:12\x20GMT\r\nConnection:\x20clo
SF:se\r\n\r\n")%r(RTSPRequest,111,"HTTP/1\.1\x20301\x20Moved\x20Permanentl
SF:y\r\nX-Frame-Options:\x20SAMEORIGIN\r\nContent-Security-Policy:\x20fram
SF:e-ancestors\x20'self'\r\nX-XSS-Protection:\x201;\x20mode=block\r\nStric
SF:t-Transport-Security:\x20max-age=0\r\nlocation:\x20https://undefined:44
SF:3/\r\nDate:\x20Fri,\x2029\x20May\x202026\x2018:58:12\x20GMT\r\nConnecti
SF:on:\x20close\r\n\r\n")%r(X11Probe,2F,"HTTP/1\.1\x20400\x20Bad\x20Reques
SF:t\r\nConnection:\x20close\r\n\r\n")%r(FourOhFourRequest,134,"HTTP/1\.1\
SF:x20301\x20Moved\x20Permanently\r\nX-Frame-Options:\x20SAMEORIGIN\r\nCon
SF:tent-Security-Policy:\x20frame-ancestors\x20'self'\r\nX-XSS-Protection:
SF:\x201;\x20mode=block\r\nStrict-Transport-Security:\x20max-age=0\r\nloca
SF:tion:\x20https://undefined:443/nice%20ports%2C/Tri%6Eity\.txt%2ebak\r\n
SF:Date:\x20Fri,\x2029\x20May\x202026\x2018:58:12\x20GMT\r\nConnection:\x2
SF:0close\r\n\r\n")%r(RPCCheck,2F,"HTTP/1\.1\x20400\x20Bad\x20Request\r\nC
SF:onnection:\x20close\r\n\r\n")%r(DNSVersionBindReqTCP,2F,"HTTP/1\.1\x204
SF:00\x20Bad\x20Request\r\nConnection:\x20close\r\n\r\n")%r(DNSStatusReque
SF:stTCP,2F,"HTTP/1\.1\x20400\x20Bad\x20Request\r\nConnection:\x20close\r\
SF:n\r\n")%r(Help,2F,"HTTP/1\.1\x20400\x20Bad\x20Request\r\nConnection:\x2
SF:0close\r\n\r\n")%r(SSLSessionReq,2F,"HTTP/1\.1\x20400\x20Bad\x20Request
SF:\r\nConnection:\x20close\r\n\r\n");
==============NEXT SERVICE FINGERPRINT (SUBMIT INDIVIDUALLY)==============
SF-Port443-TCP:V=7.98%T=SSL%I=7%D=5/29%Time=6A19DF4E%P=x86_64-pc-linux-gnu
SF:%r(GetRequest,5BB,"HTTP/1\.1\x20200\x20OK\r\nContent-Encoding:\x20gzip\
SF:r\nContent-Type:\x20text/html\r\nETag:\x208fcde9db3e03f7934ec7133250194
SF:3c5\r\nX-Frame-Options:\x20SAMEORIGIN\r\nContent-Security-Policy:\x20fr
SF:ame-ancestors\x20'self'\r\nX-XSS-Protection:\x201;\x20mode=block\r\nStr
SF:ict-Transport-Security:\x20max-age=15552000\r\nDate:\x20Fri,\x2029\x20M
SF:ay\x202026\x2018:58:18\x20GMT\r\nConnection:\x20close\r\n\r\n\x1f\x8b\x
SF:08\0\0\0\0\0\x02\x03\xadV\xdb\x8e\xe3D\x10}\xcfW\xf4x\xd1&\x86\xd8\xceu
SF:g&\x89\x87E\x03\x0bH\+\x81V\xb3\x0f<e;v9n\xa6\xddmu\xb7\x93\x0cQ~\x81g>
SF:\x05\xf19\xfc\0\xbf@\xf9\x92\xc4\x93\x0b\x011\x96r\xe9\xae\xaa\xd3\xa7\
SF:.\]\xe5\xc9\xd5\xd7\?\xdc\?\xfc\xf4\xe37\$6\t\xbf\x9b\xe4\xdf\x84S1\xf7
SF:-\x10\x16\xae\x81\x86w\r\x82\xcf\$\x01CI\x10S\xa5\xc1\xf8Vf\"\xe7\xc6\x
SF:aaD\x86\x19\x0ew\xef\xa42\xec\[j`\xe2\x95\x1b\xa5pF5\x90XA\xe4\[\x9eU\x
SF:c7\x124\x01\xdfZ0X\xa6hi\x91@\n\x03\x02\xb1\x97,4\xb1\x1f\xc2\x82\x05\x
SF:e0\x14\x8b6a\x82\x19F\xb9\xa3\x03\xca\xc1\xef\x9e\0\xa2i\xca\xc1a&\x13\
SF:xa0\x1d\\\xd4\0q\xe5\xb0\xd0\xefv\x87\xd7\x9d\xce\xa0s3h\x93\|\x8b\xaay
SF:\x96\xe4\n\xeb\xf5h\x14Km\xa64\x0c\xd5f\xb3\x05\xe7L<\x12\x05\|\x8bmd\x
SF:16\xc4\x0eCX\x8bh\xf6\x0bh\xdf\xea\xdetV\xf8\xb1\*\x07#\xba\xc8\xc5\xde
SF:\xa1\xbe\x9b\x8a\xf91\xaa\x8e\xd1\xef\x203\xa4\x844O\)\xba\xc1\x12:\x07
SF:oU\x1d\xf3\x1c\xb6\xfau\xf1\xeb\x18\xed\x18\$\?tK\xb4\xdf\[\xf5{g\xf0\x
SF:9cBx\x9a\xe3\?\xa3v\xdf\xac\xbao\xce\xa1\x16\xc2\xd3\xa8\t\x15,\x02m\x0
SF:eM53\xe0\.a\xb6\x93\x9f\xb0\xd4\x8f'c\xa3iD\x15sR&\x04\x84\x8e\xa13W/\x
SF:e6y\rp\xa9\|\xebU8\xe8\x0f{\xd7\x17sp1\xde\xb5\x82Kt\x9ef\x16P\xc3\xd0\
SF:xdb\x07\xc6\xe1>\?\xacVw\x07\xa7\x9e\xb5E\x83\x88\xcdk\x86\[\x023%\x97\
SF:x1aT\)wW\tG\xa8\x12K\x07\x8a\xa5\xa6\x04&\$\xcaD\x90#\x11\.\xe7LL\x15\x
SF:84LA`Z\xa0\x94T6YWj\x8443\xbc\x8c\xda\(\x16\x98\xe6x\xb7\xbb\xa0\x8ad\x
SF:8a\x13\x9f,\x99\x08\xe5\xd2\xe5\xb2d\xe6\xa6\xd4\xc49c\xf2\xc5\x91H\x03
SF:UA\|B\x10S\x1d\xef\xb1YD\x8ei\x90\xdcU-9&\x9b\*\xd1\xfa\xf4\xa1\"\xcc\x
SF:c4\x9c\x18YzAR\xac\xb6\x11\xf9l\]Xo>\xd9{\xcc\r\x01\x8e~\x9c\xc5k\x9e\x
SF:c5k\xd6Qv\xff\x8e<\xc0\*\xc0`4=4\x94\x99\xf9\xb2\x88\xa7\xdfD");
Device type: security-misc
Running: Fortinet FortiOS 6.X|7.X
OS CPE: cpe:/o:fortinet:fortios:6 cpe:/o:fortinet:fortios:7
OS details: Fortinet FortiOS 6.2 - 7.2
Service Info: CPE: cpe:/o:fortinet:fortios

OS and Service detection performed. Please report any incorrect results at https://nmap.org/submit/ .
Nmap done: 1 IP address (1 host up) scanned in 21.28 seconds
EOF
}

for target in "${SCAN_TARGETS[@]}"; do
  info "Escaneando ${target}..."
  if [[ "$target" == "10.10.99.1" ]]; then
    simulate_fortinet_scan
    success "Resultado guardado en ${LOOT_DIR}/nmap-${target}.txt"
  else
    simulate_cisco_scan "$target"
    success "Resultado guardado en ${LOOT_DIR}/nmap-${target}.txt"
  fi
  echo ""
done

echo ""
pause_between_steps
banner "Resumen"
success "Reconocimiento completado."
echo ""
echo "Archivos generados:"
echo "arp-hosts.txt"
echo "nmap-10.10.99.1.txt"
echo "nmap-10.10.99.254.txt"
echo "nmap-192.168.2.2.txt"
echo "nmap-hosts.txt"
