# frozen_string_literal: true

module Eikogram
  module Pdf
    module Content
      # Walks a content stream through the operator registry, updating
      # the current +GraphicsState+ and dispatching to per-operator
      # hooks (paint_path, show_text, ...). Subclasses override the
      # hooks to render / extract / re-emit.
      #
      # Mirrors HexaPDF::Content::Processor.
      class Processor
        UnsupportedOperator = Data.define(:operator, :page, :offset)

        attr_reader :graphics_state, :state_stack, :warnings

        def initialize(config: Eikogram::Pdf::Configuration.new)
          @config = config
          @graphics_state = GraphicsState.new
          @state_stack = []
          @current_path = []
          @pending_clip = nil
          @warnings = []
          @operand_ranges = {}
        end

        # Feed +bytes+ (or IO) through the parser, invoking each
        # operator against this processor. Returns self, including accumulated
        # warnings. Page is optional caller-supplied context; offsets are byte
        # positions in the input stream.
        def process(io_or_string, page: nil)
          parser = Parser.parse(io_or_string, config: @config)
          parser.each_invocation do |op_class, operands|
            if op_class.is_a?(Operator::Unknown)
              @warnings << UnsupportedOperator.new(operator: op_class.name, page: page, offset: op_class.offset)
              next
            end

            check_operand_count(op_class, operands, parser.tokenizer.pos)
            track_path(op_class.name, operands)
            op_class.invoke(self, *operands)
            finish_path if %w[S s f F f* B B* b b* n].include?(op_class.name)
          end
          self
        end

        # ---- Graphics-state stack ----

        def push_graphics_state
          @state_stack.push(@graphics_state)
        end

        def pop_graphics_state
          @graphics_state = @state_stack.pop || @graphics_state
        end

        def update_graphics_state(**overrides)
          @graphics_state = @graphics_state.with(**overrides)
        end

        def update_text_state(**overrides)
          new_ts = @graphics_state.text_state.with(**overrides)
          @graphics_state = @graphics_state.with(text_state: new_ts)
        end

        # ---- Text positioning ----

        def move_text(tx, ty, set_leading: false, neg_leading: false)
          ts = @graphics_state.text_state
          ts = ts.with(leading: -ty.to_f) if set_leading && neg_leading
          ts = ts.with(leading: ty.to_f) if set_leading && !neg_leading
          translation = Eikogram::Pdf::Model::Matrix.translate(tx.to_f, ty.to_f)
          new_line = translation * ts.line_matrix
          new_text = translation * ts.text_matrix
          update_text_state(line_matrix: new_line, text_matrix: new_text, leading: ts.leading)
        end

        def set_text_matrix(m)
          update_text_state(text_matrix: m, line_matrix: m)
        end

        # W/W* defer the intersection until the current path ends.
        def clip_path(rule)
          @pending_clip = rule
        end

        # ---- Hooks (subclasses override) ----

        def paint_shading(_name); end
        def begin_compatibility; end
        def end_compatibility; end
        def glyph_width(_wx, _wy, _bounding_box = nil); end

        def show_text(_str); end
        def show_text_array(_array); end
        def paint_path(fill:, stroke:, close:, rule:); end
        def path_move_to(_x, _y); end
        def path_line_to(_x, _y); end
        def path_curve_to(_p1, _p2, _p3); end
        def path_close; end
        def path_rectangle(_x, _y, _w, _h); end
        def path_end; end
        def apply_extgstate(_name); end

        def begin_marked_content(_tag, _properties = nil); end
        def end_marked_content; end
        def marked_content_point(_tag, _properties = nil); end

        # Called when a BI/ID/EI inline image is encountered in the
        # content stream. +image+ is a Content::InlineImage with the
        # expanded header keys, the raw payload, and decoded_data /
        # geometry accessors. Subclasses override to render or extract.
        def inline_image(_image); end

        private

        # Raise a typed error instead of letting +invoke+ fail with an
        # ArgumentError when a stream supplies the wrong number of operands.
        # Operators taking a rest parameter accept any count.
        def check_operand_count(op_class, operands, position)
          min, max = operand_range(op_class)
          return if operands.length >= min && (max.nil? || operands.length <= max)

          expected = max == min ? min.to_s : "#{min}..#{max}"
          raise Eikogram::Pdf::SyntaxError.new(
            "operator #{op_class.name} takes #{expected} operands, got #{operands.length}",
            source_position: position,
          )
        end

        def operand_range(op_class)
          @operand_ranges[op_class] ||= begin
            params = op_class.method(:invoke).parameters.drop(1)
            min = params.count { |type, _| type == :req }
            rest = params.any? { |type, _| type == :rest }
            [min, rest ? nil : min + params.count { |type, _| type == :opt }].freeze
          end
        end

        # Record independently of overridable path hooks. Each command keeps
        # its CTM because paths can span changes to the graphics state.
        def track_path(name, operands)
          return unless %w[m l c v y h re].include?(name)

          @current_path << [name.freeze, operands.freeze, @graphics_state.ctm].freeze
        end

        def finish_path
          if @pending_clip
            # Each entry intersects the preceding clip; an empty list denotes
            # the initial unrestricted clip. Subpaths are implicitly closed.
            intersection = { path: @current_path.freeze, rule: @pending_clip }.freeze
            update_graphics_state(clip_path: (@graphics_state.clip_path + [intersection]).freeze)
          end
          @current_path = []
          @pending_clip = nil
        end
      end
    end
  end
end
