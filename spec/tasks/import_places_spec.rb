# frozen_string_literal: true

RSpec.describe "directory:import_places" do
  let(:task) { Rake::Task["directory:import_places"] }
  let(:file) do
    Tempfile
      .new(%w[places .csv])
      .tap do |f|
        f.write("district,prefix,neighborhood\nSE,SE,Buckman\n")
        f.close
      end
  end

  before do
    Rake::Task.clear
    Discourse::Application.load_tasks
  end

  after { file.unlink }

  def run_task(apply:)
    ENV["APPLY"] = apply ? "1" : nil
    task.reenable
    expect { task.invoke(file.path) }.to output.to_stdout
  ensure
    ENV.delete("APPLY")
  end

  it "has one action when its file is loaded again" do
    Discourse::Application.load_tasks

    expect(task.actions.size).to eq(1)
  end

  it "only writes with APPLY=1" do
    run_task(apply: false)
    expect(DiscourseDirectory::Neighborhood.count).to eq(0)

    run_task(apply: true)
    expect(DiscourseDirectory::Neighborhood.find_by(name: "Buckman").district.name).to eq("SE")
  end
end
