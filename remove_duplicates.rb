require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first

puts "Checking for duplicates in target: #{target.name}"

# Identify duplicates by path (file name)
file_counts = Hash.new { |h, k| h[k] = [] }

target.source_build_phase.files_references.each do |file_ref|
    next unless file_ref
    file_counts[file_ref.name] << file_ref
end

duplicates_found = false

file_counts.each do |name, refs|
    if refs.count > 1
        puts "Duplicate found: #{name} (Count: #{refs.count})"
        duplicates_found = true
        
        # Keep the first one, remove the rest
        refs_to_remove = refs[1..-1]
        refs_to_remove.each do |ref|
            puts "  Removing reference: #{ref.uuid}"
            target.source_build_phase.remove_file_reference(ref)
            # Optionally remove from group if needed, but build phase is key
        end
    end
end

if duplicates_found
    project.save
    puts "Project saved with duplicates removed."
else
    puts "No duplicates found."
end
