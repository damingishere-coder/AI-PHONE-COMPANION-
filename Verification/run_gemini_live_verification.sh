#!/bin/zsh

set -euo pipefail

project_dir="$(cd "$(dirname "$0")/.." && pwd)"

if [[ -z "${GEMINI_API_KEY:-}" && -z "${GEMINI_EPHEMERAL_TOKEN:-}" ]]; then
    print -u2 "FAIL: 请只在当前 shell 环境中设置 GEMINI_API_KEY 或 GEMINI_EPHEMERAL_TOKEN。"
    exit 1
fi

for required_command in say swift; do
    if ! command -v "$required_command" >/dev/null 2>&1; then
        print -u2 "FAIL: 缺少命令：$required_command"
        exit 1
    fi
done

verification_tmp="$(mktemp -d "${TMPDIR:-/tmp}/taya-gemini-live.XXXXXX")"
interruption_wav="$verification_tmp/user-interruption.wav"

cleanup() {
    case "$verification_tmp" in
        */taya-gemini-live.*)
            [[ ! -e "$interruption_wav" ]] || /bin/unlink "$interruption_wav"
            /bin/rmdir "$verification_tmp" 2>/dev/null || true
            ;;
    esac
}
trap cleanup EXIT INT TERM

# `say` only creates the fixture. Its contents are ordinary synthesized speech;
# no credential or user recording is written to disk.
say -v Tingting \
    -o "$interruption_wav" \
    --file-format=WAVE \
    --data-format=LEI16@16000 \
    "等一下，我还有话要说"

cd "$project_dir"
GEMINI_LIVE_MODEL="gemini-3.1-flash-live-preview" \
GEMINI_INTERRUPT_WAV="$interruption_wav" \
GEMINI_VERIFY_CORE="${GEMINI_VERIFY_CORE:-1}" \
GEMINI_VERIFY_TOOLS="${GEMINI_VERIFY_TOOLS:-1}" \
GEMINI_VERIFY_SEARCH="${GEMINI_VERIFY_SEARCH:-1}" \
GEMINI_VERIFY_FUNCTION="${GEMINI_VERIFY_FUNCTION:-1}" \
swift run gemini-live-smoke-test
