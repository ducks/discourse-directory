# frozen_string_literal: true

# Core loads plugin lib/tasks through Rake.add_rakelib and again through the
# plugin's Rails engine, which would give the task two actions and run the
# import twice. Define it once.
return if Rake::Task.task_defined?("directory:import_places")

desc "Import directory districts and neighborhoods from CSV (dry run unless APPLY=1)"
task "directory:import_places", [:path] => :environment do |_, args|
  if args[:path].blank?
    abort "Usage: bin/rake 'directory:import_places[/path/to/places.csv]' [APPLY=1]"
  end

  apply = ENV["APPLY"] == "1"
  result = DiscourseDirectory::PlaceImporter.new(File.read(args[:path])).call(apply:)

  puts result.changes.empty? ? "Nothing to change." : result.changes
  result.unlisted.each { |name| puts "Not in the file, left as is: #{name}" }
  puts(
    if apply
      "Applied #{result.changes.size} changes."
    else
      "Dry run: #{result.changes.size} changes. Rerun with APPLY=1 to apply."
    end,
  )
rescue DiscourseDirectory::PlaceImporter::Error, Errno::ENOENT => e
  abort e.message
end
