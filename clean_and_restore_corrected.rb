
require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first
puts "Cleaning and restoring target (Corrected Paths): #{target.name}"

# 1. Clear existing build files
puts "Clearing #{target.source_build_phase.files_references.count} files from source build phase..."
target.source_build_phase.clear
puts "Cleared."

# 2. Add files back with correct paths
def add_files_from_dir(dir_path, group, target)
    # Add files in current dir
    Dir.glob(File.join(dir_path, '*.swift')).each do |file_path|
        file_name = File.basename(file_path)
        
        next if file_path.include?("snowballv2Tests") || file_path.include?("snowballv2UITests")

        # Find existing file ref
        file_ref = group.files.find { |f| f.path == file_name || f.name == file_name }
        
        unless file_ref
             # If group has path set, we only need filename
             file_ref = group.new_file(file_name) 
             puts "  Created reference: #{file_name} in #{group.display_name}"
        end
        
        unless target.source_build_phase.files_references.include?(file_ref)
            target.add_file_references([file_ref])
            puts "  Added: #{file_name}"
        end
    end

    # Recurse into subdirectories
    Dir.glob(File.join(dir_path, '*/')).each do |subdir_path|
        subdir_name = File.basename(subdir_path)
        next if subdir_name == "Preview Content"
        next if subdir_name == "Assets.xcassets" 
        
        # Find or create subgroup CORRECTLY
        subgroup = group.groups.find { |g| g.name == subdir_name || g.path == subdir_name }
        
        unless subgroup
            # Create new group with path set to subdir_name (relative to parent)
            subgroup = group.new_group(subdir_name, subdir_name)
            puts "  Created group: #{subdir_name} (Path: #{subdir_name})"
        else
            # Ensure path is set if missing (fix virtual groups)
            if subgroup.path.nil? || subgroup.path.empty?
                 subgroup.path = subdir_name
                 puts "  Fixed path for group: #{subdir_name}"
            end
        end
        
        add_files_from_dir(subdir_path, subgroup, target)
    end
end

root_source_dir = '/Users/petertseng/Documents/snowballv2/snowballv2'
root_group = project.main_group.find_subpath('snowballv2', true)

# Fix root group path if needed
if root_group.path.nil?
    root_group.path = 'snowballv2'
end

if root_group
    add_files_from_dir(root_source_dir, root_group, target)
    project.save
    puts "Project saved."
else
    puts "Error: Could not find root group 'snowballv2'"
end
