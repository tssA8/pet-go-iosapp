
require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first

puts "Files in target: #{target.name}"
target.source_build_phase.files_references.each do |file_ref|
    next unless file_ref
    puts "- #{file_ref.name} (Path: #{file_ref.path})"
end
