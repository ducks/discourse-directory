# frozen_string_literal: true

RSpec.describe DiscourseDirectory::PlaceImporter do
  let(:csv) { <<~CSV }
    district,prefix,neighborhood
    SE,SE,Foster-Powell
    SE,,Montavilla
    NE,ne,Alberta Arts
    Downtown,,
    ,,Riverside
  CSV

  def import(text = csv, apply: true)
    described_class.new(text).call(apply:)
  end

  it "creates districts in file order and groups neighborhoods under them" do
    result = import

    expect(DiscourseDirectory::District.ordered.pluck(:name, :prefix)).to eq(
      [%w[SE SE], %w[NE NE], ["Downtown", ""]],
    )
    expect(
      DiscourseDirectory::Neighborhood.includes(:district).to_h { |n| [n.name, n.district&.name] },
    ).to eq(
      "Foster-Powell" => "SE",
      "Montavilla" => "SE",
      "Alberta Arts" => "NE",
      "Riverside" => nil,
    )
    expect(result.changes).to include("add district SE", "add neighborhood Montavilla in SE")
  end

  it "changes nothing on a dry run" do
    result = import(apply: false)

    expect(result.changes.size).to eq(7)
    expect(DiscourseDirectory::District.count).to eq(0)
    expect(DiscourseDirectory::Neighborhood.count).to eq(0)
  end

  it "matches existing records by name, never deletes, and reports unlisted neighborhoods" do
    se = DiscourseDirectory::District.create!(name: "se")
    montavilla = DiscourseDirectory::Neighborhood.create!(name: "MONTAVILLA")
    riverside = DiscourseDirectory::Neighborhood.create!(name: "Riverside", district: se)
    mississippi = DiscourseDirectory::Neighborhood.create!(name: "Mississippi")

    result = import

    expect(se.reload.prefix).to eq("SE")
    expect(montavilla.reload.district).to eq(se)
    expect(riverside.reload.district).to eq(se)
    expect(mississippi.reload).to be_present
    expect(result.unlisted).to eq(["Mississippi"])
    expect(result.changes).to include("set se prefix to SE", "group MONTAVILLA under se")

    expect(import.changes).to be_empty
  end

  it "places existing shops by a new prefix once applied" do
    shop = DiscourseDirectory::Shop.create!(name: "Rose City Tattoo", address: "1 NE Alberta St")

    import

    expect(shop.reload.district.name).to eq("NE")
  end

  it "rejects the whole file on an invalid row" do
    expect {
      import("district,prefix,neighborhood\nSE,SE,Buckman\nNE,N E,Alberta\n")
    }.to raise_error(described_class::Error, /Line 3: Prefix is invalid/)
    expect { import("district,prefix,neighborhood\nSE,SE,\nSE,S,Buckman\n") }.to raise_error(
      described_class::Error,
      /Line 3: SE has two prefixes/,
    )
    expect { import("district,prefix,neighborhood\nSE,,Buckman\nNE,,buckman\n") }.to raise_error(
      described_class::Error,
      /Line 3: buckman is listed under SE and NE/,
    )
    expect { import("name,quadrant\nBuckman,SE\n") }.to raise_error(
      described_class::Error,
      /headers/,
    )
    expect { import("district,prefix,neighborhood\n\"SE,SE,Buckman\n") }.to raise_error(
      described_class::Error,
      /Unreadable CSV/,
    )

    expect(DiscourseDirectory::District.count).to eq(0)
    expect(DiscourseDirectory::Neighborhood.count).to eq(0)
  end
end
