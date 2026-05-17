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

project.save

# Shared scheme so `xcodebuild -scheme Pitchly` works headlessly
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(target)
scheme.set_launch_target(target)
scheme.save_as(proj_path, 'Pitchly', true)
puts 'OK packages+scheme'
