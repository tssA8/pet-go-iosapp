require 'xcodeproj'
project = Xcodeproj::Project.open('snowballv2.xcodeproj')
target = project.targets.find { |t| t.name == 'snowballv2' }

if target
  target.build_configurations.each do |config|
    # Enable Modules (Method 1)
    config.build_settings['CLANG_ENABLE_MODULES'] = 'YES'
    
    # Enable Modules (Method 2 - Swift specific)
    config.build_settings['SWIFT_ENABLE_BATCH_MODE'] = 'YES' 

    # Fix FRAMEWORK_SEARCH_PATHS
    fsp = config.build_settings['FRAMEWORK_SEARCH_PATHS']
    if fsp
      if fsp.is_a?(Array)
        unless fsp.include?('$(inherited)')
          fsp << '$(inherited)' 
          puts "Added $(inherited) to FRAMEWORK_SEARCH_PATHS (Array) in #{config.name}"
        end
      elsif fsp.is_a?(String)
        unless fsp.include?('$(inherited)')
          config.build_settings['FRAMEWORK_SEARCH_PATHS'] = "$(inherited) #{fsp}"
          puts "Added $(inherited) to FRAMEWORK_SEARCH_PATHS (String) in #{config.name}"
        end
      end
    end
    
    # Fix LIBRARY_SEARCH_PATHS just in case
    lsp = config.build_settings['LIBRARY_SEARCH_PATHS']
    if lsp
       if lsp.is_a?(Array)
        unless lsp.include?('$(inherited)')
          lsp << '$(inherited)'
           puts "Added $(inherited) to LIBRARY_SEARCH_PATHS (Array) in #{config.name}"
        end
      elsif lsp.is_a?(String)
        unless lsp.include?('$(inherited)')
          config.build_settings['LIBRARY_SEARCH_PATHS'] = "$(inherited) #{lsp}"
          puts "Added $(inherited) to LIBRARY_SEARCH_PATHS (String) in #{config.name}"
        end
      end
    end
  end
  project.save
  puts "Updated build settings"
else
  puts "Target snowballv2 not found"
end
