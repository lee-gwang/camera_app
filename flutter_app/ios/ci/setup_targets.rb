# CI(macOS)에서 Runner.xcodeproj에 Flutter 템플릿이 모르는 것들을 붙인다. Mac이 없어서 Xcode로 직접 못 넣기 때문.
#   1) Runner/Native/*.swift, Shared/*.swift → Runner 타깃 소스
#   1-1) Runner.entitlements (Associated Domains: 카톡 초대 링크)
#   2) CatCamWidgets 위젯 확장(Live Activity) 타깃을 만들고 앱 안(PlugIns/)에 넣기
# 여러 번 돌려도 같은 결과가 되도록 이미 있으면 건너뛴다.
# 사용: ruby ci/setup_targets.rb   (flutter_app/ios 에서)
require 'xcodeproj'

IOS_DIR = File.expand_path('..', __dir__)
project = Xcodeproj::Project.open(File.join(IOS_DIR, 'Runner.xcodeproj'))
runner = project.targets.find { |t| t.name == 'Runner' }
abort 'Runner target not found' unless runner

def swift_files(dir)
  Dir.glob(File.join(IOS_DIR, dir, '*.swift')).map { |p| File.basename(p) }.sort
end

def ensure_group(parent, name)
  parent.children.find { |c| c.display_name == name && c.is_a?(Xcodeproj::Project::Object::PBXGroup) } ||
    parent.new_group(name, name)
end

def ensure_file(group, name)
  group.files.find { |f| f.path == name } || group.new_file(name)
end

def add_sources(target, refs)
  have = target.source_build_phase.files_references
  refs.each { |r| target.source_build_phase.add_file_reference(r) unless have.include?(r) }
end

# 1) Native + Shared → Runner
runner_group = project.main_group.children.find { |c| c.display_name == 'Runner' }
native_group = ensure_group(runner_group, 'Native')
native_refs = swift_files('Runner/Native').map { |f| ensure_file(native_group, f) }
shared_group = ensure_group(project.main_group, 'Shared')
shared_refs = swift_files('Shared').map { |f| ensure_file(shared_group, f) }
add_sources(runner, native_refs + shared_refs)

# 1-1) Runner 권한(entitlements): 카톡 초대 링크용 Associated Domains (Runner/Runner.entitlements)
ensure_file(runner_group, 'Runner.entitlements')
runner.build_configurations.each { |c| c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements' }

# 2) 위젯 확장
ext = project.targets.find { |t| t.name == 'CatCamWidgets' }
unless ext
  ext = project.new_target(:app_extension, 'CatCamWidgets', :ios, '16.2')
  widgets_group = ensure_group(project.main_group, 'CatCamWidgets')
  src_refs = swift_files('CatCamWidgets').map { |f| ensure_file(widgets_group, f) }
  add_sources(ext, src_refs + shared_refs)
  ext.add_resources([ensure_file(widgets_group, 'Assets.xcassets')])
  ensure_file(widgets_group, 'Info.plist')

  ext.build_configurations.each do |c|
    s = c.build_settings
    s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.leegwang.catcam.widgets'
    s['PRODUCT_NAME'] = '$(TARGET_NAME)'
    s['INFOPLIST_FILE'] = 'CatCamWidgets/Info.plist'
    s['GENERATE_INFOPLIST_FILE'] = 'NO'
    s['IPHONEOS_DEPLOYMENT_TARGET'] = '16.2'
    s['SWIFT_VERSION'] = '5.0'
    s['TARGETED_DEVICE_FAMILY'] = '1,2'
    s['SKIP_INSTALL'] = 'YES'
    s['CODE_SIGN_STYLE'] = 'Automatic'
    s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
    s['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = ''
  end

  runner.add_dependency(ext)
  embed = runner.new_copy_files_build_phase('Embed Foundation Extensions')
  embed.symbol_dst_subfolder_spec = :plug_ins
  bf = embed.add_file_reference(ext.product_reference)
  bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
  # Flutter의 "Thin Binary" 스크립트보다 앞에 둬야 빌드 순환 오류가 안 난다.
  runner.build_phases.delete(embed)
  thin = runner.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
  runner.build_phases.insert(thin || runner.build_phases.length, embed)
end

project.save
puts "Runner sources: +#{native_refs.size} native, +#{shared_refs.size} shared; widget target: #{ext.name}"
