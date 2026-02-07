
require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first
puts "Restoring files to target: #{target.name}"

# Function to recursively add files
def add_files_from_dir(dir_path, group, target)
    Dir.glob(File.join(dir_path, '*.swift')).each do |file_path|
        file_name = File.basename(file_path)
        
        # specific check to avoid adding tests to main target
        next if file_path.include?("snowballv2Tests") || file_path.include?("snowballv2UITests")

        # Find or create file reference
        file_ref = group.find_file_by_path(file_name) 
        
        # If not found in group, we might need to look deeper or create it
        # But groups usually map to folders.
        # Let's just create it if missing in the group corresponding to dir.
        unless file_ref
             file_ref = group.new_file(file_name)
        end
        
        # Add to target
        unless target.source_build_phase.files_references.include?(file_ref)
            target.add_file_references([file_ref])
            puts "  Added: #{file_name}"
        end
    end

    # Recurse into subdirectories
    Dir.glob(File.join(dir_path, '*/')).each do |subdir_path|
        subdir_name = File.basename(subdir_path)
        next if subdir_name == "Preview Content" # Skip preview content?
        next if subdir_name == "Assets.xcassets" 
        
        # Find or create subgroup
        subgroup = group.find_subpath(subdir_name, true)
        
        add_files_from_dir(subdir_path, subgroup, target)
    end
end

# Root group for source files is usually 'snowballv2' under main group
root_source_dir = '/Users/petertseng/Documents/snowballv2/snowballv2'
root_group = project.main_group.find_subpath('snowballv2', true)

if root_group
    add_files_from_dir(root_source_dir, root_group, target)
    project.save
    puts "Project saved."
else
    puts "Error: Could not find root group 'snowballv2'"
end
