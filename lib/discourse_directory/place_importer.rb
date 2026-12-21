# frozen_string_literal: true

require "csv"

module DiscourseDirectory
  # Loads a city's districts and neighborhoods from CSV with the headers
  # district, prefix and neighborhood:
  #
  #   district,prefix,neighborhood
  #   SE,SE,Foster-Powell
  #   SE,,Sellwood-Moreland
  #   Downtown,,
  #   ,,Riverside
  #
  # A row may name only a district, only a neighborhood, or both. Districts
  # are created in file order. Names match existing records with case
  # ignored; a listed neighborhood is grouped under its row's district, and
  # one listed without a district keeps its grouping. Nothing is deleted:
  # neighborhoods missing from the file are reported. Any invalid row
  # aborts the import, so it applies all of the file or none of it.
  class PlaceImporter
    HEADERS = %w[district prefix neighborhood].freeze
    MAX_ROWS = 5_000

    class Error < StandardError
    end

    Result = Struct.new(:changes, :unlisted, keyword_init: true)

    def initialize(csv)
      @csv = csv
    end

    def call(apply: false)
      rows = parse
      result = Result.new(changes: [], unlisted: [])

      District.transaction do
        districts = import_districts(rows, result.changes)
        import_neighborhoods(rows, districts, result.changes)
        result.unlisted = unlisted_neighborhoods(rows)
        raise ActiveRecord::Rollback if !apply
      end

      result
    end

    private

    def parse
      table = CSV.parse(@csv.to_s.delete_prefix("﻿"), headers: true, strip: true)
      headers = table.headers.compact.map(&:downcase)
      if headers.sort != HEADERS.sort
        raise Error, "Expected the headers #{HEADERS.join(",")}, found #{headers.join(",")}"
      end
      raise Error, "More than #{MAX_ROWS} rows" if table.size > MAX_ROWS

      table
        .each
        .with_index(2)
        .filter_map do |row, line|
          values = row.to_h.transform_keys(&:downcase).transform_values(&:to_s)
          next if values.values.all?(&:blank?)

          values.merge("line" => line)
        end
    rescue CSV::MalformedCSVError => e
      raise Error, "Unreadable CSV: #{e.message}"
    end

    def import_districts(rows, changes)
      prefixes = {}
      rows.each do |row|
        next if row["district"].blank? || row["prefix"].blank?

        key = row["district"].downcase
        if prefixes[key] && prefixes[key] != row["prefix"].upcase
          fail!(row, "#{row["district"]} has two prefixes, #{prefixes[key]} and #{row["prefix"]}")
        end
        prefixes[key] = row["prefix"].upcase
      end

      existing = District.all.index_by { |district| district.name.downcase }
      next_sort = (District.maximum(:sort_order) || -1) + 1
      rows
        .filter_map { |row| row if row["district"].present? }
        .uniq { |row| row["district"].downcase }
        .to_h do |row|
          key = row["district"].downcase
          district = existing[key]
          if district.nil?
            district = District.new(name: row["district"], sort_order: next_sort)
            next_sort += 1
            changes << "add district #{district.name}"
          end
          if prefixes.key?(key) && district.prefix != prefixes[key]
            changes << "set #{district.name} prefix to #{prefixes[key]}" if district.persisted?
            district.prefix = prefixes[key]
          end
          save!(district, row)
          [key, district]
        end
    end

    def import_neighborhoods(rows, districts, changes)
      existing = Neighborhood.all.index_by { |neighborhood| neighborhood.name.downcase }
      listed_under = {}
      rows.each do |row|
        next if row["neighborhood"].blank?

        key = row["neighborhood"].downcase
        if row["district"].present?
          previous = listed_under[key]
          if previous && previous.casecmp(row["district"]) != 0
            fail!(row, "#{row["neighborhood"]} is listed under #{previous} and #{row["district"]}")
          end
          listed_under[key] = row["district"]
        end

        neighborhood =
          existing[row["neighborhood"].downcase] ||= Neighborhood.new(name: row["neighborhood"])
        district = districts[row["district"].downcase] if row["district"].present?

        if neighborhood.new_record?
          changes << [
            "add neighborhood #{neighborhood.name}",
            (" in #{district.name}" if district),
          ].join
        elsif district && neighborhood.district_id != district.id
          changes << "group #{neighborhood.name} under #{district.name}"
        else
          next
        end

        neighborhood.district = district if district
        save!(neighborhood, row)
      end
    end

    def unlisted_neighborhoods(rows)
      listed = rows.filter_map { |row| row["neighborhood"].presence&.downcase }.to_set
      Neighborhood
        .ordered
        .reject { |neighborhood| listed.include?(neighborhood.name.downcase) }
        .map(&:name)
    end

    def save!(record, row)
      return if record.save

      fail!(row, record.errors.full_messages.to_sentence)
    end

    def fail!(row, message)
      raise Error, "Line #{row["line"]}: #{message}"
    end
  end
end
