require 'xcodeproj'
proj_path = 'Pitchly.xcodeproj'
project = Xcodeproj::Project.open(proj_path)
target = project.targets.find { |t| t.name == 'Pitchly' } or abort 'no Pitchly target'

root = project.root_object
root.package_references ||= []

# Local package: PitchlyCore
# Note: Xcode 26 (objectVersion 77) uses relativePath, not path, for XCLocalSwiftPackageReference
unless root.package_references.any? { |r| r.is_a?(Xcodeproj::Project::Object::XCLocalSwiftPackageReference) && (r.relative_path == 'PitchlyCore' || r.path == 'PitchlyCore') }
  lref = project.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference)
  lref.relative_path = 'PitchlyCore'
  root.package_references << lref
  ldep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  ldep.product_name = 'PitchlyCore'
  ldep.package = lref
  target.package_product_dependencies << ldep
  bf = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  bf.product_ref = ldep
  target.frameworks_build_phase.files << bf
end

# Remote package: supabase-swift -> product Supabase
url = 'https://github.com/supabase/supabase-swift'
unless root.package_references.any? { |r| r.is_a?(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference) && r.repositoryURL == url }
  rref = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
  rref.repositoryURL = url
  rref.requirement = { 'kind' => 'upToNextMajorVersion', 'minimumVersion' => '2.0.0' }
  root.package_references << rref
  rdep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  rdep.product_name = 'Supabase'
  rdep.package = rref
  target.package_product_dependencies << rdep
  bf2 = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  bf2.product_ref = rdep
  target.frameworks_build_phase.files << bf2
end

vapi_url = 'https://github.com/VapiAI/ios'
unless root.package_references.any? { |r| r.is_a?(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference) && r.repositoryURL == vapi_url }
  vref = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
  vref.repositoryURL = vapi_url
  vref.requirement = { 'kind' => 'branch', 'branch' => 'main' }
  root.package_references << vref
  vdep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  vdep.product_name = 'Vapi'
  vdep.package = vref
  target.package_product_dependencies << vdep
  bf = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  bf.product_ref = vdep
  target.frameworks_build_phase.files << bf
end

# Microphone usage description (app target uses GENERATE_INFOPLIST_FILE).
# Idempotent: only sets if absent so re-runs don't churn the project.
mic_desc = 'Pitchly uses your microphone so you can speak with the AI buyer during live practice calls.'
target.build_configurations.each do |config|
  config.build_settings['INFOPLIST_KEY_NSMicrophoneUsageDescription'] ||= mic_desc
end

# Wire Pitchly/Secrets.xcconfig (gitignored) as the app target's base build
# configuration. The xcconfig defines SUPABASE_URL / SUPABASE_ANON_KEY /
# FUNCTIONS_BASE_URL → exposed to build phases as env vars. A post-generation
# build phase below injects them into Info.plist via PlistBuddy (Apple's
# INFOPLIST_KEY_* mechanism only honors a fixed set of Apple-defined keys;
# custom keys get silently dropped). Re-runnable idempotently; if the xcconfig
# is absent the vars resolve to empty and PitchlyApp falls back to fake mode.
secrets_path = 'Pitchly/Secrets.xcconfig'
secrets_ref = project.files.find { |f| f.path == secrets_path || f.real_path.to_s.end_with?(secrets_path) }
secrets_ref ||= project.new_file(secrets_path)
target.build_configurations.each do |config|
  config.base_configuration_reference = secrets_ref
  # Clean up the prior (futile) INFOPLIST_KEY_* attempt for custom keys.
  %w[INFOPLIST_KEY_SUPABASE_URL INFOPLIST_KEY_SUPABASE_ANON_KEY INFOPLIST_KEY_FUNCTIONS_BASE_URL].each do |k|
    config.build_settings.delete(k)
  end
  # Disable Xcode 14+ User Script Sandboxing so the inject phase below can
  # PlistBuddy-write the generated Info.plist. Without this the sandbox grants
  # the plist as INPUT only and PlistBuddy silently fails to save.
  config.build_settings['ENABLE_USER_SCRIPT_SANDBOXING'] = 'NO'
end

# Post-generation Run Script phase: inject custom keys into Info.plist.
# Always update the phase's script + paths so changes here propagate; the phase
# itself is created at most once (idempotent on name).
inject_phase_name = 'Inject custom Info.plist keys from xcconfig'
phase = target.build_phases.find { |p| p.respond_to?(:name) && p.name == inject_phase_name }
phase ||= target.new_shell_script_build_phase(inject_phase_name)
phase.shell_path = '/bin/bash'
phase.shell_script = <<~SH
  set -euo pipefail
  PLIST="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
  echo "inject-info-plist: PLIST=$PLIST exists=$([ -f "$PLIST" ] && echo yes || echo no)"
  echo "inject-info-plist: SUPABASE_URL_len=${#SUPABASE_URL} FUNCTIONS_BASE_URL_len=${#FUNCTIONS_BASE_URL} SUPABASE_ANON_KEY_len=${#SUPABASE_ANON_KEY}"
  [ -f "$PLIST" ] || { echo "warning: Info.plist not found — skipping"; exit 0; }
  inject() {
    local key="$1" value="$2"
    [ -z "$value" ] && return 0
    /usr/libexec/PlistBuddy -c "Add :${key} string ${value}" "$PLIST" 2>/dev/null \
      || /usr/libexec/PlistBuddy -c "Set :${key} ${value}" "$PLIST"
  }
  inject SUPABASE_URL       "${SUPABASE_URL:-}"
  inject SUPABASE_ANON_KEY  "${SUPABASE_ANON_KEY:-}"
  inject FUNCTIONS_BASE_URL "${FUNCTIONS_BASE_URL:-}"
SH
# Declaring the Info.plist as an input forces Xcode to schedule this script
# AFTER ProcessInfoPlistFile (which generates it). Empty output_paths keeps
# the phase running every build (the resulting "no outputs" warning is fine).
phase.input_paths = ['$(TARGET_BUILD_DIR)/$(INFOPLIST_PATH)']
phase.output_paths = []

project.save

# Shared scheme so `xcodebuild -scheme Pitchly` works headlessly
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(target)
scheme.set_launch_target(target)
scheme.save_as(proj_path, 'Pitchly', true)
puts 'OK packages+scheme'
