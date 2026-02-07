require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first

puts "Sources in Compile Sources Phase:"
counts = Hash.new(0)
target.source_build_phase.files_references.each do |file_ref|
    next unless file_ref
    puts "- #{file_ref.path} (Name: #{file_ref.name}, UUID: #{file_ref.uuid})"
    counts[file_ref.path || file_ref.name] += 1
end

puts "\nDuplicates:"
counts.each do |path, count|
    puts "- #{path}: #{count}" if count > 1
end
