require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first
group = project.main_group.find_subpath('snowballv2/Data/Service', true)

files = [
  'VideoRecorderService.swift',
  'PhotoLibraryService.swift',
  'ScryptedService.swift',
  'LocalCameraSession.swift'
]

files.each do |file_name|
  file_ref = group.find_file_by_path(file_name) || group.new_file(file_name)
  unless target.source_build_phase.files_references.include?(file_ref)
    target.add_file_references([file_ref])
    puts "Added #{file_name} to target"
  else
    puts "#{file_name} already in target"
  end
end

project.save
