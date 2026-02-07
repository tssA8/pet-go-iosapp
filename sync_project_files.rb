
# sync_project_files.rb
# usage: ruby sync_project_files.rb
# Scans the snowballv2 directory and adds any missing Swift files to the main target.

require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first
puts "Syncing project files for target: #{target.name}"

added_count = 0

def add_files_from_dir(dir_path, group, target, counter)
    # Add files in current dir
    Dir.glob(File.join(dir_path, '*.swift')).each do |file_path|
        file_name = File.basename(file_path)
        
        next if file_path.include?("snowballv2Tests") || file_path.include?("snowballv2UITests")

        # Find existing file ref (check name or path)
        file_ref = group.files.find { |f| f.path == file_name || f.name == file_name }
        
        unless file_ref
             # Create reference
             file_ref = group.new_file(file_name) 
             puts "  Created reference: #{file_name} in #{group.display_name}"
        end
        
        unless target.source_build_phase.files_references.include?(file_ref)
            target.add_file_references([file_ref])
            puts "  Added to target: #{file_name}"
            # Increment counter (hacky way in ruby closure/reference, use instance var or return)
            # We'll just print.
        end
    end

    # Recurse into subdirectories
    Dir.glob(File.join(dir_path, '*/')).each do |subdir_path|
        subdir_name = File.basename(subdir_path)
        next if subdir_name == "Preview Content"
        next if subdir_name == "Assets.xcassets" 
        
        # Find or create subgroup
        # Check by name or path
        subgroup = group.groups.find { |g| g.name == subdir_name || g.path == subdir_name }
        
        unless subgroup
            # Create new group with path
            subgroup = group.new_group(subdir_name, subdir_name)
            puts "  Created group: #{subdir_name}"
        else
            # Ensure path is set
            if subgroup.path.nil? || subgroup.path.empty?
                 subgroup.path = subdir_name
                 puts "  Fixed path for group: #{subdir_name}"
            end
        end
        
        add_files_from_dir(subdir_path, subgroup, target, counter)
    end
end

root_source_dir = '/Users/petertseng/Documents/snowballv2/snowballv2'
root_group = project.main_group.find_subpath('snowballv2', true)

# Fix root group path if needed
if root_group.path.nil?
    root_group.path = 'snowballv2'
end

if root_group
    add_files_from_dir(root_source_dir, root_group, target, added_count)
    project.save
    puts "Sync complete."
else
    puts "Error: Could not find root group 'snowballv2'"
end
