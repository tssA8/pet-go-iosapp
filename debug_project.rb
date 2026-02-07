require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
puts "Project opened: #{project.path}"
main_group = project.main_group
puts "Main group children: #{main_group.children.map(&:name)}"

target = project.targets.first
puts "Target: #{target.name}"
puts "Source files count: #{target.source_build_phase.files_references.count}"

service_group = main_group.find_subpath('snowballv2/Data/Service', false)
if service_group
  puts "Found 'Data/Service': #{service_group.path}"
  puts "Start adding files..."
  
  files = [
    'VideoRecorderService.swift',
    'PhotoLibraryService.swift',
    'ScryptedService.swift',
    'LocalCameraSession.swift'
  ]
  
  files.each do |file_name|
    puts "Processing #{file_name}..."
    file_ref = service_group.find_file_by_path(file_name)
    if file_ref
      puts "  Found file_ref: #{file_ref}"
    else
      puts "  Creating file_ref..."
      file_ref = service_group.new_file(file_name)
    end
    
    if target.source_build_phase.files_references.include?(file_ref)
      puts "  Already in target"
    else
      target.add_file_references([file_ref])
      puts "  Added to target"
    end
  end
  project.save
  puts "Project saved."
else
  puts "Could not find group 'snowballv2/Data/Service'"
end
