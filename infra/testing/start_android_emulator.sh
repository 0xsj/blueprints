#!/bin/sh
# Start a test-only Android emulator with hardware-accelerated Vulkan.
#
#   sh infra/testing/start_android_emulator.sh [AVD_NAME] [PORT]
#
# On macOS the emulator draws Vulkan on the processor (SwiftShader) unless it
# is told to use MoltenVK. A Godot game using the Mobile renderer then takes
# 20 to 45 seconds to show its first frame and runs at about 24 frames a
# second; with MoltenVK the same build starts in about 5 seconds and holds 60.
#
# The AVD name must start with "Automation", so an everyday preview emulator
# is never started or reconfigured by this script.
set -eu

avd=${1:-Automation_Blueprints}
port=${2:-5580}
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}

case "$avd" in
  Automation-*|Automation_*) ;;
  *) echo "Refusing to start '$avd': the name must start with Automation- or Automation_." >&2; exit 2 ;;
esac

if [ "$(uname -s)" = "Darwin" ]; then
  export ANDROID_EMU_VK_ICD=moltenvk
fi
echo "Starting $avd on emulator-$port (Vulkan driver: ${ANDROID_EMU_VK_ICD:-default})"
exec "$sdk/emulator/emulator" -avd "$avd" -port "$port" -no-snapshot -no-boot-anim -gpu host
