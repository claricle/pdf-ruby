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

        # A +gs+ / +sh+ operand that names a resource the page does not have.
        MissingResource = Data.define(:category, :name, :page)

        EXTGSTATE_SCALARS = {
          LW: :line_width, LC: :line_cap, LJ: :line_join, ML: :miter_limit,
          FL: :flatness, CA: :stroke_alpha, ca: :fill_alpha,
          AIS: :alpha_is_shape, OPM: :overprint_mode
        }.freeze

        # A +gs+ entry whose value has the wrong type for its key; skipped.
        InvalidExtGState = Data.define(:key, :value, :page)

        # An +sh+ operand whose resource is not a dictionary or has a missing
        # or unknown /ShadingType; the hook is not called.
        InvalidShading = Data.define(:name, :value, :page)

        SHADING_CLASSES = {
          1 => Eikogram::Pdf::Model::Type::ShadingType1, 2 => Eikogram::Pdf::Model::Type::ShadingType2,
          3 => Eikogram::Pdf::Model::Type::ShadingType3, 4 => Eikogram::Pdf::Model::Type::ShadingType4,
          5 => Eikogram::Pdf::Model::Type::ShadingType5, 6 => Eikogram::Pdf::Model::Type::ShadingType6,
          7 => Eikogram::Pdf::Model::Type::ShadingType7
        }.freeze

        NUMERIC_SLOTS = %i[line_width line_cap line_join miter_limit flatness
                           stroke_alpha fill_alpha overprint_mode].freeze

        attr_reader :graphics_state, :state_stack, :warnings, :resources

        def initialize(config: Eikogram::Pdf::Configuration.new)
          @config = config
          @graphics_state = GraphicsState.new
          @state_stack = []
          @current_path = []
          @pending_clip = nil
          @warnings = []
          @resources = nil
          @document = nil
          @operand_ranges = {}
        end

        # Feed +bytes+ (or IO) through the parser, invoking each
        # operator against this processor. Returns self, including accumulated
        # warnings. Page is optional caller-supplied context; offsets are byte
        # positions in the input stream. +resources+ (a Resources dictionary or
        # Hash) is where +gs+ and +sh+ look names up; it defaults to the page's
        # (inherited) /Resources. Pass a form's resources when processing a form.
        def process(io_or_string, page: nil, resources: nil)
          # Resources persist across calls (like the graphics state); a call
          # that names a page or resources replaces them.
          if page || resources
            @page = page
            resources ||= (page.resources if page.is_a?(Eikogram::Pdf::Model::Type::Page))
            @document = [resources, page].find { |o| o.is_a?(Eikogram::Pdf::Model::Object) && o.document }&.document
            # Parsed pages often hold /Resources as an indirect reference.
            @resources = resolve_reference(resources)
          end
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

        # +sh+: look the name up in /Shading and hand the typed shading to
        # #draw_shading with the current graphics state. Override either.
        def paint_shading(name)
          entry = lookup_resource(:Shading, name)
          if entry.nil?
            @warnings << MissingResource.new(category: :Shading, name: name, page: @page)
            return
          end

          shading = typed_shading(entry)
          if shading.nil?
            @warnings << InvalidShading.new(name: name, value: entry, page: @page)
            return
          end

          draw_shading(shading, @graphics_state)
        end

        def draw_shading(_shading, _graphics_state); end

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

        # +gs+: map the named /ExtGState dictionary onto the graphics state.
        # Only keys present in the dictionary change anything.
        def apply_extgstate(name)
          params = lookup_resource(:ExtGState, name)
          if params.nil?
            @warnings << MissingResource.new(category: :ExtGState, name: name, page: @page)
            return
          end

          update_graphics_state(**extgstate_overrides(params))
        end

        def begin_marked_content(_tag, _properties = nil); end
        def end_marked_content; end
        def marked_content_point(_tag, _properties = nil); end

        # Called when a BI/ID/EI inline image is encountered in the
        # content stream. +image+ is a Content::InlineImage with the
        # expanded header keys, the raw payload, and decoded_data /
        # geometry accessors. Subclasses override to render or extract.
        def inline_image(_image); end

        private

        def extgstate_overrides(params)
          overrides = {}
          EXTGSTATE_SCALARS.each do |key, slot|
            value = entry_of(params, key)
            next if value.nil?

            if NUMERIC_SLOTS.include?(slot) && !(value.is_a?(Numeric) && value.finite?)
              @warnings << InvalidExtGState.new(key: key, value: value, page: @page)
              next
            end
            overrides[slot] = value
          end
          blend = entry_of(params, :BM)
          blend = blend.to_a.first if blend.is_a?(Array) || blend.is_a?(Eikogram::Pdf::Model::PdfArray)
          overrides[:blend_mode] = blend unless blend.nil?
          mask = entry_of(params, :SMask)
          overrides[:soft_mask] = (mask == :None ? nil : mask) unless mask.nil?
          dash = entry_of(params, :D)
          if dash_pair?(dash)
            # Array#to_a returns the receiver: dup so the state never shares
            # the resource's array.
            overrides[:dash_pattern] = [dash.to_a[0].to_a.dup, dash.to_a[1].to_i]
          elsif !dash.nil?
            @warnings << InvalidExtGState.new(key: :D, value: dash, page: @page)
          end
          # GraphicsState keeps one overprint flag: /OP, else /op.
          overprint = entry_of(params, :OP)
          overprint = entry_of(params, :op) if overprint.nil?
          overrides[:overprint] = overprint unless overprint.nil?
          overrides
        end

        def dash_pair?(dash)
          return false unless dash.is_a?(Array) || dash.is_a?(Eikogram::Pdf::Model::PdfArray)

          pair = dash.to_a
          pair.length == 2 && (pair[0].is_a?(Array) || pair[0].is_a?(Eikogram::Pdf::Model::PdfArray)) &&
            pair[1].is_a?(Numeric)
        end

        # Resource entries from a plain Hash come back unwrapped; give them the
        # dictionary class for their /ShadingType. Typed objects pass through.
        def typed_shading(entry)
          return entry if SHADING_CLASSES.values.any? { |klass| entry.is_a?(klass) }

          fields = entry.is_a?(Eikogram::Pdf::Model::Cos::Dictionary) ? entry.value : entry
          return nil unless fields.is_a?(Hash)

          klass = SHADING_CLASSES[fields[:ShadingType]]
          return nil if klass.nil?

          build_shading(klass, entry, fields)
        end

        def build_shading(klass, entry, fields)
          args = entry.equal?(fields) ? {} : { oid: entry.oid, gen: entry.gen, document: entry.document }
          if klass < Eikogram::Pdf::Model::Cos::Stream
            args[:stream] = entry.is_a?(Eikogram::Pdf::Model::Cos::Stream) ? entry.stream : "".b
          end
          klass.new(fields, **args)
        end

        def lookup_resource(category, name)
          entry_of(entry_of(@resources, category), name)
        end

        def entry_of(container, key)
          key = key.to_sym if key.is_a?(String)
          value = case container
                  when Eikogram::Pdf::Model::Cos::Dictionary, Hash then container[key]
                  end
          resolve_reference(value)
        end

        # Plain-Hash resources keep indirect references; resolve them through
        # the page's document. An unresolvable reference counts as missing.
        def resolve_reference(value)
          return value unless value.is_a?(Eikogram::Pdf::Model::Reference)
          return nil if @document.nil?

          resolved = value.deref(@document)
          if resolved.is_a?(Eikogram::Pdf::Model::Object) && !resolved.is_a?(Eikogram::Pdf::Model::Cos::Dictionary)
            resolved = resolved.value
          end
          resolved.is_a?(Eikogram::Pdf::Model::Reference) ? nil : resolved
        end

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
