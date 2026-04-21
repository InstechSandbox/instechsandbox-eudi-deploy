#!/usr/bin/env python3

import argparse
import json
from copy import deepcopy
from pathlib import Path


PROFILES = {
    "verifier-first",
    "issuer-first",
    "full-public-demo",
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Render a deployment-ready runtime-config manifest for a selected public slice."
    )
    parser.add_argument("--base-config", required=True, help="Base runtime config manifest path.")
    parser.add_argument("--base-domain", required=True, help="Base public domain, for example test.example.com.")
    parser.add_argument("--profile", required=True, choices=sorted(PROFILES), help="Runtime slice profile to render.")
    parser.add_argument("--output", required=True, help="Output runtime config manifest path.")
    return parser.parse_args()


def component_lookup(config: dict) -> dict[str, dict]:
    return {component["name"]: component for component in config.get("components", [])}


def reset_components(config: dict) -> None:
    for component in config.get("components", []):
        component["environment"] = {}
        component["secrets"] = {}
        component["desired_count"] = 0


def render_profile(config: dict, base_domain: str, profile: str) -> dict:
    rendered = deepcopy(config)
    rendered["capture_status"] = f"generated-{profile}"
    rendered["generated_profile"] = profile
    rendered["generated_base_domain"] = base_domain
    reset_components(rendered)
    components = component_lookup(rendered)

    auth_url = f"https://auth.{base_domain}"
    issuer_url = f"https://issuer.{base_domain}"
    issuer_api_url = f"https://issuer-api.{base_domain}"
    verifier_url = f"https://verifier.{base_domain}"
    verifier_api_url = f"https://verifier-api.{base_domain}"
    verifier_backend_internal_url = "http://test-verifier-backend.test.runtime.internal:8080"

    if profile in {"verifier-first", "full-public-demo"}:
        components["verifier-backend"]["environment"] = {
            "MANAGEMENT_HEALTH_MAIL_ENABLED": "false",
            "SERVER_PORT": "8080",
            "VERIFIER_ALLOWEDREDIRECTURISCHEMES": "https",
            "VERIFIER_AUTHORIZATIONREQUESTSCHEME": "eudi-openid4vp",
            "VERIFIER_CLIENTIDPREFIX": "pre-registered",
            "VERIFIER_CLIENTMETADATA_RESPONSEENCRYPTION_ALGORITHM": "ECDH-ES",
            "VERIFIER_CLIENTMETADATA_RESPONSEENCRYPTION_METHOD": "A128GCM",
            "VERIFIER_IRISHLIFE_CUSTOMERBASEURL": verifier_url,
            "VERIFIER_IRISHLIFE_PIDISSUERCHAIN_PATH": "classpath:irishlife/LocalUtopiaDsSelfSigned.pem",
            "VERIFIER_JAR_SIGNING_ALGORITHM": "ES256",
            "VERIFIER_JAR_SIGNING_KEY": "GenerateRandom",
            "VERIFIER_MAXAGE": "PT6400M",
            "VERIFIER_ORIGINALCLIENTID": "Verifier",
            "VERIFIER_PRESENTATIONS_CLEANUP_MAXAGE": "P10D",
            "VERIFIER_PUBLICURL": verifier_api_url,
            "VERIFIER_REQUESTJWT_EMBED": "ByReference",
            "VERIFIER_REQUESTJWT_REQUESTURIMETHOD": "Get",
            "VERIFIER_RESPONSE_MODE": "DirectPost",
        }
        components["verifier-backend"]["desired_count"] = 1
        components["verifier-ui"]["environment"] = {
            "HOST_API": verifier_backend_internal_url,
        }
        components["verifier-ui"]["desired_count"] = 1

    if profile in {"issuer-first", "full-public-demo"}:
        components["issuer-auth-server"]["environment"] = {
            "AUTH_AUTHORIZATION_REDIRECT_URL": f"{issuer_api_url}/auth_choice",
            "AUTH_BASE_URL": auth_url,
            "AUTH_LOG_FILE": "/tmp/oidc_log/logs.log",
        }
        components["issuer-auth-server"]["desired_count"] = 1
        components["issuer-backend"]["environment"] = {
            "ALLOW_LOCAL_UTOPIA_SIGNER_FALLBACK": "true",
            "ALLOW_MISSING_REVOCATION_DATA": "true",
            "AUTH_SERVER_INTERNAL_URL": auth_url,
            "AUTH_SERVER_VERIFY_TLS": "true",
            "CREDENTIAL_KEY": "/tmp/eudiw/pid-issuer-runtime/privKey/credential_request_ec.pem",
            "DEFAULT_FRONTEND_URL": issuer_url,
            "DYNAMIC_PRESENTATION_URL": f"{verifier_url}/ui/presentations/",
            "NONCE_KEY": "/tmp/eudiw/pid-issuer-runtime/privKey/nonce_rsa2048.pem",
            "PRIVKEY_PATH": "/tmp/eudiw/pid-issuer-runtime/privKey/",
            "REVOCATION_SERVICE_URL": f"{issuer_api_url}/token_status_list/take",
            "REVOKE_SERVICE_URL": f"{issuer_api_url}/token_status_list/set",
            "SERVICE_URL": issuer_api_url,
            "SERVICE_VERIFY_TLS": "true",
            "TRUSTED_CAS_PATH": "/tmp/eudiw/pid-issuer-runtime/cert/",
            "VERIFY_USER_ENDPOINT": f"{auth_url}/verify/user",
        }
        components["issuer-backend"]["secrets"] = {
            "UTOPIA_SIGNER_CERT_DER_BASE64": "/test/runtime/issuer-backend/utopia_signer_cert_der_base64",
            "UTOPIA_SIGNER_CERT_PEM": "/test/runtime/issuer-backend/utopia_signer_cert_pem",
            "UTOPIA_SIGNER_KEY_PEM": "/test/runtime/issuer-backend/utopia_signer_key_pem",
        }
        components["issuer-backend"]["desired_count"] = 1
        components["issuer-frontend"]["environment"] = {
            "ISSUER_URL": issuer_api_url,
            "OAUTH_URL": auth_url,
            "SERVICE_URL": issuer_url,
        }
        components["issuer-frontend"]["desired_count"] = 1

    return rendered


def main() -> None:
    args = parse_args()
    base_config_path = Path(args.base_config)
    base_config = json.loads(base_config_path.read_text(encoding="utf-8"))
    rendered = render_profile(base_config, args.base_domain.strip().strip("/"), args.profile)

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(rendered, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()