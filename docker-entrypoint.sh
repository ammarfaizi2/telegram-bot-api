#!/usr/bin/env bash
#
# Translate TELEGRAM_* environment variables into telegram-bot-api CLI flags.
# Any additional arguments passed to the container are appended verbatim, so
# you can still run e.g. `docker run <image> --help`.
#
set -euo pipefail

# If no arguments were given, or the first one is a flag, run the server.
if [[ "$#" -eq 0 || "${1:0:1}" == "-" ]]; then
    set -- telegram-bot-api "$@"
fi

if [[ "$1" == "telegram-bot-api" ]]; then
    shift
    passthrough=("$@")

    # Informational flags must work without any configuration.
    for a in "${passthrough[@]}"; do
        case "$a" in
            -h | --help | --version)
                exec telegram-bot-api "${passthrough[@]}"
                ;;
        esac
    done

    # Persistent working directory (matches the VOLUME / bind mount).
    : "${TELEGRAM_DIR:=/var/lib/telegram-bot-api}"

    # api-id / api-hash are read directly from TELEGRAM_API_ID and
    # TELEGRAM_API_HASH by the server, but validate them for a clear message.
    if [[ -z "${TELEGRAM_API_ID:-}" || -z "${TELEGRAM_API_HASH:-}" ]]; then
        echo "ERROR: TELEGRAM_API_ID and TELEGRAM_API_HASH must be set." >&2
        echo "       Obtain them at https://my.telegram.org" >&2
        exit 1
    fi

    args=(--dir "$TELEGRAM_DIR")

    # add_opt <flag> <value>: append "<flag> <value>" only when value is set.
    add_opt() {
        if [[ -n "${2:-}" ]]; then
            args+=("$1" "$2")
        fi
    }

    # Boolean: enable local mode for truthy values.
    case "${TELEGRAM_LOCAL:-}" in
        1 | true | TRUE | yes | YES | on | ON) args+=(--local) ;;
    esac

    add_opt --http-port               "${TELEGRAM_HTTP_PORT:-}"
    add_opt --http-ip-address         "${TELEGRAM_HTTP_IP:-}"
    add_opt --http-stat-port          "${TELEGRAM_STAT_PORT:-}"
    add_opt --http-stat-ip-address    "${TELEGRAM_STAT_IP:-}"
    add_opt --temp-dir                "${TELEGRAM_TEMP_DIR:-}"
    add_opt --filter                  "${TELEGRAM_FILTER:-}"
    add_opt --max-webhook-connections "${TELEGRAM_MAX_WEBHOOK_CONNECTIONS:-}"
    add_opt --max-connections         "${TELEGRAM_MAX_CONNECTIONS:-}"
    add_opt --verbosity               "${TELEGRAM_VERBOSITY:-}"
    add_opt --log                     "${TELEGRAM_LOG_FILE:-}"
    add_opt --proxy                   "${TELEGRAM_PROXY:-}"

    # Free-form extra flags (intentionally word-split).
    if [[ -n "${TELEGRAM_EXTRA_ARGS:-}" ]]; then
        # shellcheck disable=SC2206
        args+=(${TELEGRAM_EXTRA_ARGS})
    fi

    set -- telegram-bot-api "${args[@]}" "${passthrough[@]}"
fi

exec "$@"
