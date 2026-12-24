# frozen_string_literal: true

module Eikogram
  module Pdf
    module Compare
      # Result of comparing two PDFs. Immutable value object.
      class Report
        # GLOBAL READ-ONLY: the empty diff handed to every Ractor.
        EMPTY_DIFF = Ractor.make_shareable({ added: [], removed: [], common: [], changed: [] })

        attr_reader :page_count_delta, :per_page_text_diffs,
                    :font_diff, :color_space_diff, :xobject_diff, :image_count_delta,
                    :outline_diff, :metadata_diff, :structural_diffs

        def initialize(page_count_delta:, per_page_text_diffs:, font_diff:,
                       image_count_delta:, outline_diff:, metadata_diff:,
                       structural_diffs:, color_space_diff: EMPTY_DIFF, xobject_diff: EMPTY_DIFF)
          @page_count_delta = page_count_delta
          @per_page_text_diffs = per_page_text_diffs.freeze
          @font_diff = font_diff.freeze
          @color_space_diff = color_space_diff.freeze
          @xobject_diff = xobject_diff.freeze
          @image_count_delta = image_count_delta
          @outline_diff = outline_diff.freeze
          @metadata_diff = metadata_diff.freeze
          @structural_diffs = structural_diffs.freeze
          freeze
        end

        def equivalent?
          return false unless @page_count_delta.zero?
          return false unless @per_page_text_diffs.empty?
          return false unless @font_diff[:added].empty? && @font_diff[:removed].empty?
          return false unless Array(@font_diff[:changed]).empty?
          return false unless diff_empty?(@color_space_diff) && diff_empty?(@xobject_diff)
          return false unless @image_count_delta.zero?
          return false unless @structural_diffs.empty?

          true
        end

        def similarity
          total_checks = 0
          passing = 0

          total_checks += 1
          passing += 1 if @page_count_delta.zero?

          total_checks += @per_page_text_diffs.length + 1
          passing += @per_page_text_diffs.count { |d| d[:similarity] > 0.95 } + 1

          total_checks += 1
          passing += 1 if @font_diff[:added].empty? && @font_diff[:removed].empty?

          total_checks += 1
          passing += 1 if @image_count_delta.zero?

          total_checks + 1
          passing + (@structural_diffs.empty? ? 1 : 0)
          (passing.to_f / (total_checks + 1)).round(4)
        end

        def to_h
          {
            equivalent: equivalent?,
            similarity: similarity,
            page_count_delta: @page_count_delta,
            per_page_text_diffs: @per_page_text_diffs,
            font_diff: @font_diff,
            color_space_diff: @color_space_diff,
            xobject_diff: @xobject_diff,
            image_count_delta: @image_count_delta,
            outline_diff: @outline_diff,
            metadata_diff: @metadata_diff,
            structural_diffs: @structural_diffs,
          }
        end

        def summary
          font_changes = @font_diff[:added].length + @font_diff[:removed].length +
            Array(@font_diff[:changed]).length
          status = equivalent? ? "EQUIVALENT" : "DIFFERENT"
          sim = (similarity * 100).round(1)
          "#{status} (#{sim}% similarity, page_delta=#{@page_count_delta}, " \
            "text_diffs=#{@per_page_text_diffs.length}, " \
            "font_changes=#{font_changes}, " \
            "color_space_changes=#{diff_size(@color_space_diff)}, " \
            "xobject_changes=#{diff_size(@xobject_diff)})"
        end

        private

        def diff_size(diff)
          diff[:added].length + diff[:removed].length + diff[:changed].length
        end

        def diff_empty?(diff)
          diff_size(diff).zero?
        end
      end
    end
  end
end
