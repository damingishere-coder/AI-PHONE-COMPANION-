#!/bin/zsh

set -euo pipefail

verification_dir="${0:A:h}"
project_dir="${verification_dir:h}"
secret_file="${project_dir}/Config/Secrets.xcconfig"

if [[ ! -f "$secret_file" ]]; then
    print -u2 'FAIL: Config/Secrets.xcconfig 不存在，请先完成本机签名配置。'
    exit 1
fi

print -n '请粘贴新 Gemini API Key（输入不会显示），然后按回车：'
IFS= read -r -s gemini_key
print

if (( ${#gemini_key} < 20 )); then
    unset gemini_key
    print -u2 'FAIL: Key 为空或长度异常，未修改本地配置。'
    exit 1
fi

case "$gemini_key" in
    (*[!A-Za-z0-9._-]*)
        unset gemini_key
        print -u2 'FAIL: Key 含有异常字符，未修改本地配置。'
        exit 1
        ;;
esac

umask 077
temporary_file="$(mktemp "${secret_file}.tmp.XXXXXX")"
backup_file="$(mktemp "${secret_file}.backup.XXXXXX")"
cp "$secret_file" "$backup_file"

cleanup() {
    unset gemini_key debug_value release_value
    [[ ! -e "$temporary_file" ]] || /bin/unlink "$temporary_file"
    [[ ! -e "$backup_file" ]] || /bin/unlink "$backup_file"
}
trap cleanup EXIT INT TERM

replaced=0
while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == GEMINI_API_KEY*'='* ]]; then
        if (( replaced == 0 )); then
            print -r -- "GEMINI_API_KEY[config=Debug] = ${gemini_key}" >> "$temporary_file"
            replaced=1
        fi
    else
        print -r -- "$line" >> "$temporary_file"
    fi
done < "$secret_file"

if (( replaced == 0 )); then
    print -r -- "GEMINI_API_KEY[config=Debug] = ${gemini_key}" >> "$temporary_file"
fi

chmod 600 "$temporary_file"
mv "$temporary_file" "$secret_file"

debug_value="$(xcodebuild \
    -project "${project_dir}/AIPhoneCompanion.xcodeproj" \
    -scheme AIPhoneCompanion \
    -configuration Debug \
    -showBuildSettings 2>/dev/null \
    | sed -n 's/^[[:space:]]*GEMINI_API_KEY = //p' \
    | head -n 1)"
release_value="$(xcodebuild \
    -project "${project_dir}/AIPhoneCompanion.xcodeproj" \
    -scheme AIPhoneCompanion \
    -configuration Release \
    -showBuildSettings 2>/dev/null \
    | sed -n 's/^[[:space:]]*GEMINI_API_KEY = //p' \
    | head -n 1)"

if [[ -z "$debug_value" || -n "$release_value" ]]; then
    mv "$backup_file" "$secret_file"
    print -u2 'FAIL: Debug/Release 隔离验证失败，已恢复原配置。'
    exit 1
fi

unset gemini_key debug_value release_value
/bin/unlink "$backup_file"
print 'PASS: 新 Key 已仅写入本机 Debug 配置；Release 保持为空。'
print '注意：这只验证本地安全隔离，不代表 Google 服务认证成功；请继续运行真实 Gemini Live 验证。'
