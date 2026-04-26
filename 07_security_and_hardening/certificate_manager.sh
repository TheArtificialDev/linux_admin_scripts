#!/usr/bin/env bash
# =============================================================================
# certificate_manager.sh — Generate, sign, and renew TLS certificates
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps openssl

log_header "TLS Certificate Manager"

ACTION=$(menu "Certificate Manager" \
  "Generate self-signed certificate" \
  "Generate CSR (Certificate Signing Request)" \
  "Sign CSR with local CA" \
  "Create local CA" \
  "Renew Let's Encrypt certificate" \
  "Install certificate to Nginx/Apache" \
  "Inspect existing certificate" \
  "Convert certificate format (PEM/DER/PFX)")

CERT_DIR=$(prompt_input "Certificate directory" "/etc/ssl/local")
mkdir -p "$CERT_DIR"

case "$ACTION" in
  "Generate self-signed certificate")
    DOMAIN=$(prompt_input "Domain / Common Name")
    DAYS=$(prompt_input "Valid for days" "365")
    KEY_SIZE=$(prompt_input "Key size (2048/4096)" "4096")
    COUNTRY=$(prompt_input "Country (2 letter)" "US")
    ORG=$(prompt_input "Organization" "My Company")

    openssl req -x509 -newkey rsa:"$KEY_SIZE" \
      -keyout "$CERT_DIR/${DOMAIN}.key" \
      -out "$CERT_DIR/${DOMAIN}.crt" \
      -days "$DAYS" -nodes \
      -subj "/C=${COUNTRY}/O=${ORG}/CN=${DOMAIN}" \
      -addext "subjectAltName=DNS:${DOMAIN},DNS:www.${DOMAIN}"

    chmod 600 "$CERT_DIR/${DOMAIN}.key"
    log_success "Self-signed certificate created:"
    echo -e "  Key : ${BOLD}$CERT_DIR/${DOMAIN}.key${RESET}"
    echo -e "  Cert: ${BOLD}$CERT_DIR/${DOMAIN}.crt${RESET}"
    openssl x509 -in "$CERT_DIR/${DOMAIN}.crt" -noout -dates -subject ;;

  "Generate CSR (Certificate Signing Request)")
    DOMAIN=$(prompt_input "Domain")
    KEY_SIZE=$(prompt_input "Key size" "4096")
    COUNTRY=$(prompt_input "Country" "US")
    ORG=$(prompt_input "Organization" "My Company")
    openssl req -new -newkey rsa:"$KEY_SIZE" -nodes \
      -keyout "$CERT_DIR/${DOMAIN}.key" \
      -out "$CERT_DIR/${DOMAIN}.csr" \
      -subj "/C=${COUNTRY}/O=${ORG}/CN=${DOMAIN}"
    log_success "CSR generated: $CERT_DIR/${DOMAIN}.csr"
    openssl req -in "$CERT_DIR/${DOMAIN}.csr" -noout -text | grep -E "Subject:|Public Key" ;;

  "Create local CA")
    CA_NAME=$(prompt_input "CA name" "MyLocalCA")
    DAYS=$(prompt_input "CA validity (days)" "3650")
    openssl genrsa -out "$CERT_DIR/ca.key" 4096
    openssl req -new -x509 -days "$DAYS" -key "$CERT_DIR/ca.key" \
      -out "$CERT_DIR/ca.crt" \
      -subj "/CN=${CA_NAME}/O=Local CA"
    chmod 600 "$CERT_DIR/ca.key"
    log_success "Local CA created:"
    echo -e "  CA Key : $CERT_DIR/ca.key"
    echo -e "  CA Cert: $CERT_DIR/ca.crt" ;;

  "Sign CSR with local CA")
    CSR=$(prompt_input "Path to .csr file")
    CA_CERT="$CERT_DIR/ca.crt"
    CA_KEY="$CERT_DIR/ca.key"
    [[ ! -f "$CA_CERT" ]] && { log_error "CA cert not found: $CA_CERT"; exit 1; }
    DOMAIN=$(basename "$CSR" .csr)
    DAYS=$(prompt_input "Validity (days)" "365")
    openssl x509 -req -in "$CSR" -CA "$CA_CERT" -CAkey "$CA_KEY" \
      -CAcreateserial -out "$CERT_DIR/${DOMAIN}.crt" -days "$DAYS"
    log_success "Certificate signed: $CERT_DIR/${DOMAIN}.crt" ;;

  "Renew Let's Encrypt certificate")
    check_deps certbot
    DOMAIN=$(prompt_input "Domain to renew (or blank for all)")
    if [[ -n "$DOMAIN" ]]; then
      certbot renew --cert-name "$DOMAIN" --non-interactive
    else
      certbot renew --non-interactive
    fi
    log_success "Let's Encrypt renewal complete." ;;

  "Inspect existing certificate")
    CERT=$(prompt_input "Path to certificate file (.crt or .pem)")
    openssl x509 -in "$CERT" -noout -text 2>/dev/null | \
      grep -E "Subject:|Issuer:|Not Before|Not After|DNS:" ;;

  "Convert certificate format (PEM/DER/PFX)")
    FORMAT_FROM=$(menu "From format" "PEM" "DER" "PFX/P12")
    FORMAT_TO=$(menu "To format" "PEM" "DER" "PFX/P12")
    INPUT=$(prompt_input "Input file path")
    OUTPUT=$(prompt_input "Output file path")
    case "${FORMAT_FROM}-${FORMAT_TO}" in
      "PEM-DER") openssl x509 -in "$INPUT" -outform DER -out "$OUTPUT" ;;
      "DER-PEM") openssl x509 -in "$INPUT" -inform DER -out "$OUTPUT" ;;
      "PEM-PFX/P12")
        KEY=$(prompt_input "Private key file")
        openssl pkcs12 -export -out "$OUTPUT" -inkey "$KEY" -in "$INPUT" ;;
      "PFX/P12-PEM")
        openssl pkcs12 -in "$INPUT" -out "$OUTPUT" -nodes ;;
      *) log_error "Unsupported conversion." ;;
    esac
    log_success "Converted: $OUTPUT" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
