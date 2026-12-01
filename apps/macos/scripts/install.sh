#!/bin/zsh
# Installs or updates weekly report from the published update feed:
#   curl -fsSL https://raw.githubusercontent.com/saul-LinY/partner-report-agent/main/apps/macos/scripts/install.sh | zsh
# Downloads the latest signed release (curl downloads carry no quarantine flag), installs into /Applications when the
# account may write there, else into ~/Applications (no admin rights needed), replaces an earlier copy and opens it.
set -euo pipefail

feed="https://raw.githubusercontent.com/saul-LinY/partner-report-agent/main/apps/macos/appcast.xml"
name="weekly report.app"
fail() { print -u2 "安装失败：$1"; exit 1; }

[[ "$(uname -m)" == "arm64" ]] || fail "只支持 Apple 芯片（M 系列）的 Mac。"
[[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ]] || fail "需要 macOS 14 或更高版本，当前是 $(sw_vers -productVersion)。"

print "正在读取最新版本…"
appcast=$(curl -fsSL --retry 3 "$feed") || fail "连不上下载服务器，请检查网络后重试。"
url=$(print -r -- "$appcast" | grep -o 'enclosure url="[^"]*"' | head -1 | cut -d'"' -f2)
version=$(print -r -- "$appcast" | grep -o '<sparkle:shortVersionString>[^<]*' | head -1 | cut -d'>' -f2)
[[ -n "$url" ]] || fail "没有找到安装包地址。"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
print "正在下载 weekly report $version…"
curl -fL --retry 3 --progress-bar -o "$work/app.zip" "$url" || fail "下载中断，请重试。"
ditto -x -k "$work/app.zip" "$work" || fail "安装包损坏，请重试。"
codesign --verify --deep --strict "$work/$name" 2>/dev/null || fail "安装包签名校验未通过，请重试。"

# The system Applications folder needs an admin account; a standard account installs into its own one.
target="${WEEKLY_REPORT_INSTALL_DIR:-}"
if [[ -z "$target" ]]; then
  if [[ -w /Applications ]]; then target=/Applications; else target="$HOME/Applications"; fi
  # Replace an earlier copy where it is, so there is never a second, stale App.
  for existing in "/Applications/$name" "$HOME/Applications/$name"; do
    if [[ -d "$existing" && -w "${existing:h}" ]]; then target="${existing:h}"; break; fi
  done
fi
mkdir -p "$target" 2>/dev/null || true
[[ -w "$target" ]] || fail "没有权限写入 $target。"

osascript -e 'quit app "weekly report"' >/dev/null 2>&1 || true
pkill -x "weekly report" 2>/dev/null || true
rm -rf "$target/$name"
ditto "$work/$name" "$target/$name" || fail "无法写入 $target。"
xattr -dr com.apple.quarantine "$target/$name" 2>/dev/null || true

print "已安装 weekly report $version 到 $target"
[[ -n "${WEEKLY_REPORT_NO_OPEN:-}" ]] || open "$target/$name"
