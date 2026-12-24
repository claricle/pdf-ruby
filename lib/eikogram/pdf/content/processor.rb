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
        # A `gs` operand that names no ExtGState in the resources
        # (+reason+ :missing) or one that does not resolve to a dictionary
        # (+reason+ :unreadable).
        ExtGStateUnavailable = Data.define(:name, :page, :reason)
        # An `sh` operand that names no shading in the resources
        # (+reason+ :missing) or one that is not a dictionary or stream
        # with a known /ShadingType (+reason+ :unreadable). #draw_shading
        # is not called.
        ShadingUnavailable = Data.define(:name, :page, :reason)
        # A `Do` operand that names no XObject in the resources (+reason+
        # :missing), or one that is not an Image or Form XObject or whose
        # form content cannot be decoded (+reason+ :unreadable).
        XObjectUnavailable = Data.define(:name, :page, :reason)
        # The /Group of a Form XObject with /S /Transparency (s11.6.6):
        # /I, /K (false when absent) and /CS (nil when absent).
        TransparencyGroup = Data.define(:isolated, :knockout, :color_space)

        # ExtGState scalar entries (s8.4.5, Table 57) and the GraphicsState
        # field each one sets, with the operand classes it may have.
        BOOLEAN = [TrueClass, FalseClass].freeze
        # GLOBAL READ-ONLY: built once, deep-frozen and shareable, so every
        # Ractor reads the same catalogue (an unshareable constant raises
        # Ractor::IsolationError in a worker Ractor).
        EXTGSTATE_SCALARS = Ractor.make_shareable(
          {
            LW: [:line_width, [Numeric]],
            LC: [:line_cap, [Integer]],
            LJ: [:line_join, [Integer]],
            ML: [:miter_limit, [Numeric]],
            CA: [:stroke_alpha, [Numeric]],
            ca: [:fill_alpha, [Numeric]],
            AIS: [:alpha_is_shape, BOOLEAN],
            TK: [:text_knockout, BOOLEAN],
          }
        )

        SHADING_CLASSES = {
          1 => Eikogram::Pdf::Model::Type::ShadingType1, 2 => Eikogram::Pdf::Model::Type::ShadingType2,
          3 => Eikogram::Pdf::Model::Type::ShadingType3, 4 => Eikogram::Pdf::Model::Type::ShadingType4,
          5 => Eikogram::Pdf::Model::Type::ShadingType5, 6 => Eikogram::Pdf::Model::Type::ShadingType6,
          7 => Eikogram::Pdf::Model::Type::ShadingType7
        }.freeze

        attr_reader :graphics_state, :state_stack, :warnings, :resources, :document

        # +resources+ is the Resources dictionary in effect for the content
        # (a Hash, a COS dictionary, or a Reference); +document+ resolves
        # indirect references in it. Both are optional: without them `gs`
        # records an ExtGStateUnavailable warning and `sh` a
        # ShadingUnavailable warning.
        def initialize(config: Eikogram::Pdf::Configuration.new, resources: nil, document: nil)
          @config = config
          @resources = resources
          @document = document
          # Not @page: subclasses (TextCollector) keep their page object there.
          @warning_page = nil
          @graphics_state = GraphicsState.new
          @state_stack = []
          @current_path = []
          @pending_clip = nil
          @warnings = []
          @operand_ranges = {}
          # Identities of the Form XObjects being drawn, outermost first.
          @form_stack = []
          # Content bytes walked so far, charged against
          # "filter.max_decoded_bytes" as forms are entered.
          @content_bytes = 0
        end

        # Feed +bytes+ (or IO) through the parser, invoking each
        # operator against this processor. Returns self, including accumulated
        # warnings. Page is optional caller-supplied context; offsets are byte
        # positions in the input stream (or in the Form XObject being drawn).
        def process(io_or_string, page: nil)
          @warning_page = page
          @form_stack = []
          @content_bytes = io_or_string.is_a?(String) ? io_or_string.bytesize : 0
          walk(io_or_string)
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

        # A font_name override (from Tf) replaces any font an earlier
        # `gs /Font` set, so only one font is ever in effect.
        def update_text_state(**overrides)
          new_ts = @graphics_state.text_state.with(**overrides)
          state_overrides = { text_state: new_ts }
          state_overrides[:font] = nil if overrides.key?(:font_name)
          @graphics_state = @graphics_state.with(**state_overrides)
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

        # `sh`: look the name up in the /Shading resources and hand the
        # typed shading to #draw_shading with the current graphics state.
        # A missing or unreadable shading records a ShadingUnavailable
        # warning instead. Override either method.
        def paint_shading(name)
          resource_dict = dictionary(@resources) || {}
          table = dictionary(resource_dict[:Shading]) || {}
          return warn_shading(name, :missing) unless table.key?(name)

          shading = typed_shading(resolve(table[name]))
          return warn_shading(name, :unreadable) unless shading

          draw_shading(shading, @graphics_state)
        rescue Eikogram::Pdf::Error
          warn_shading(name, :unreadable)
        end

        def draw_shading(_shading, _graphics_state); end

        # `Do`: look the name up in the /XObject resources. An Image goes
        # to #draw_image with the current graphics state. A Form is drawn
        # in place (s8.10.1): the graphics state is saved, /Matrix is
        # concatenated onto the CTM, the clip is intersected with /BBox,
        # the form's /Resources (or else the current ones) take effect and
        # its content stream is processed; then everything is restored. A
        # /Group /S /Transparency form is bracketed by
        # #begin_transparency_group and #end_transparency_group.
        #
        # A missing or unreadable XObject records an XObjectUnavailable
        # warning. A form that invokes itself, or forms nested deeper than
        # "content.max_form_depth", raise FormRecursionError; form content
        # counts toward "filter.max_decoded_bytes" with the page's own.
        def paint_xobject(name)
          xobject, fields = lookup_xobject(name)
          return unless xobject

          case plain(fields[:Subtype])
          when :Image then draw_image(xobject, @graphics_state)
          when :Form then paint_form(name, xobject, fields)
          else warn_xobject(name, :unreadable)
          end
        end

        def draw_image(_image, _graphics_state); end
        def begin_transparency_group(_group, _graphics_state); end
        def end_transparency_group(_group); end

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

        # `gs`: merge the named ExtGState's known entries into the current
        # graphics state. Entries of the wrong type are ignored; a missing
        # or unreadable dictionary records an ExtGStateUnavailable warning.
        def apply_extgstate(name)
          resource_dict = dictionary(@resources) || {}
          table = dictionary(resource_dict[:ExtGState]) || {}
          return warn_extgstate(name, :missing) unless table.key?(name)

          params = dictionary(table[name])
          return warn_extgstate(name, :unreadable) unless params

          apply_extgstate_params(params)
        rescue Eikogram::Pdf::Error
          warn_extgstate(name, :unreadable)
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

        def walk(io_or_string)
          parser = Parser.parse(io_or_string, config: @config)
          parser.each_invocation do |op_class, operands|
            if op_class.is_a?(Operator::Unknown)
              @warnings << UnsupportedOperator.new(operator: op_class.name, page: @warning_page,
                                                   offset: op_class.offset)
              next
            end

            check_operand_count(op_class, operands, parser.tokenizer.pos)
            track_path(op_class.name, operands)
            op_class.invoke(self, *operands)
            finish_path if %w[S s f F f* B B* b b* n].include?(op_class.name)
          end
        end

        # [xobject, its fields Hash], or nil after recording a warning.
        def lookup_xobject(name)
          resource_dict = dictionary(@resources) || {}
          table = dictionary(resource_dict[:XObject]) || {}
          return warn_xobject(name, :missing) unless table.key?(name)

          xobject = resolve(table[name])
          fields = dictionary(xobject)
          return warn_xobject(name, :unreadable) unless fields

          [xobject, fields]
        rescue Eikogram::Pdf::Error
          warn_xobject(name, :unreadable)
        end

        def paint_form(name, form, fields)
          identity = form_identity(form)
          guard_form_recursion(identity)
          content = form_content(form)
          return warn_xobject(name, :unreadable) unless content

          charge_content_bytes(content.bytesize)
          draw_form(identity, fields, content)
        end

        def draw_form(identity, fields, content)
          saved = [@graphics_state, @state_stack, @current_path, @pending_clip, @resources]
          @form_stack.push(identity)
          begin
            @state_stack = []
            @current_path = []
            @pending_clip = nil
            @resources = fields[:Resources] || @resources
            update_graphics_state(ctm: form_matrix(fields[:Matrix]) * @graphics_state.ctm)
            clip_to_bbox(fields[:BBox])
            group = transparency_group(fields[:Group])
            begin_transparency_group(group, @graphics_state) if group
            walk(content)
            end_transparency_group(group) if group
          ensure
            @form_stack.pop
            @graphics_state, @state_stack, @current_path, @pending_clip, @resources = saved
          end
        end

        # [oid, gen] for an indirect form, else [nil, nil, object_id] so a
        # direct form is still recognised when it recurs.
        def form_identity(form)
          oid = form.is_a?(Eikogram::Pdf::Model::Object) ? form.oid.to_i : 0
          oid.positive? ? [oid, form.gen.to_i].freeze : [nil, nil, form.object_id].freeze
        end

        def guard_form_recursion(identity)
          limit = @config["content.max_form_depth"]
          oid, gen = identity
          if @form_stack.include?(identity)
            raise Eikogram::Pdf::FormRecursionError.new(
              "Form XObject #{oid.inspect} #{gen.inspect} R invokes itself", oid: oid, gen: gen, depth_limit: limit
            )
          end
          return if @form_stack.length < limit

          raise Eikogram::Pdf::FormRecursionError.new(
            "Form XObjects nest deeper than #{limit}", oid: oid, gen: gen, depth_limit: limit
          )
        end

        # Decoded content bytes, "" for a form given as a plain Hash, or
        # nil when the stream cannot be decoded.
        def form_content(form)
          form.is_a?(Eikogram::Pdf::Model::Cos::Stream) ? form.decoded_stream : "".b
        rescue Eikogram::Pdf::Error
          nil
        end

        # The aggregate content limit Page#decoded_content applies to the
        # page's streams, extended over every form drawn.
        def charge_content_bytes(count)
          limit = @config["filter.max_decoded_bytes"]
          return unless limit.is_a?(Integer)

          @content_bytes += count
          return if @content_bytes <= limit

          raise Eikogram::Pdf::FilterError, "Content decoded byte limit exceeded (#{limit}) drawing Form XObjects"
        end

        def form_matrix(value)
          numbers = numeric_array(value, 6)
          numbers ? Eikogram::Pdf::Model::Matrix.new(*numbers.map(&:to_f)) : Eikogram::Pdf::Model::Matrix.identity
        end

        # Intersect the clip with /BBox, a rectangle in form space.
        def clip_to_bbox(value)
          box = numeric_array(value, 4)
          return unless box

          x0, x1 = [box[0], box[2]].minmax
          y0, y1 = [box[1], box[3]].minmax
          path = [["re", [x0, y0, x1 - x0, y1 - y0].freeze, @graphics_state.ctm].freeze].freeze
          intersection = { path: path, rule: :nonzero }.freeze
          update_graphics_state(clip_path: (@graphics_state.clip_path + [intersection]).freeze)
        end

        def transparency_group(value)
          group = dictionary(value)
          return nil unless group && plain(group[:S]) == :Transparency

          TransparencyGroup.new(isolated: plain(group[:I]) == true, knockout: plain(group[:K]) == true,
                                color_space: plain(group[:CS]))
        end

        # The plain numbers of +value+ when it is an array of +length+
        # numbers, else nil.
        def numeric_array(value, length)
          array = plain(value)
          return nil unless array.is_a?(Array) && array.length == length

          numbers = array.map { |n| plain(n) }
          numbers.all?(Numeric) ? numbers : nil
        end

        def warn_xobject(name, reason)
          @warnings << XObjectUnavailable.new(name: name, page: @warning_page, reason: reason)
          nil
        end

        def apply_extgstate_params(params)
          overrides = {}
          EXTGSTATE_SCALARS.each do |key, (field, classes)|
            next unless params.key?(key)

            value = plain(params[key])
            overrides[field] = value if classes.any? { |klass| value.is_a?(klass) }
          end
          merge_dash(overrides, plain(params[:D])) if params.key?(:D)
          merge_blend_mode(overrides, plain(params[:BM])) if params.key?(:BM)
          merge_soft_mask(overrides, params[:SMask]) if params.key?(:SMask)
          update_graphics_state(**overrides) unless overrides.empty?
          merge_font(plain(params[:Font])) if params.key?(:Font)
        end

        # /D [dash_array phase], stored the way the `d` operator stores it.
        def merge_dash(overrides, value)
          return unless value.is_a?(Array) && value.length == 2

          array = plain(value[0])
          phase = plain(value[1])
          return unless array.is_a?(Array) && phase.is_a?(Numeric)

          dashes = array.map { |n| plain(n) }
          return unless dashes.all?(Numeric)

          overrides[:dash_pattern] = [dashes.freeze, phase.to_i].freeze
        end

        # /BM is a name or (deprecated) an array of names; the first one
        # is used.
        def merge_blend_mode(overrides, value)
          mode = value.is_a?(Array) ? plain(value.first) : value
          overrides[:blend_mode] = mode if mode.is_a?(Symbol)
        end

        # /SMask is /None (no mask) or a soft-mask dictionary.
        def merge_soft_mask(overrides, value)
          resolved = plain(value)
          if resolved == :None
            overrides[:soft_mask] = nil
          elsif (mask = dictionary(value))
            overrides[:soft_mask] = mask
          end
        end

        # /Font [font size] sets the font and size in one entry. It replaces
        # any font name an earlier Tf set, which named a different font.
        def merge_font(value)
          return unless value.is_a?(Array) && value.length == 2

          font = dictionary(value[0])
          size = plain(value[1])
          return unless font && size.is_a?(Numeric)

          text_state = @graphics_state.text_state.with(font_name: nil, font_size: size)
          update_graphics_state(font: [font, size].freeze, text_state: text_state)
        end

        def warn_extgstate(name, reason)
          @warnings << ExtGStateUnavailable.new(name: name, page: @warning_page, reason: reason)
          nil
        end

        def warn_shading(name, reason)
          @warnings << ShadingUnavailable.new(name: name, page: @warning_page, reason: reason)
          nil
        end

        # Plain-Hash entries come back unwrapped; give them the dictionary
        # class for their /ShadingType. Typed objects pass through, and a
        # parsed COS dictionary or stream keeps its oid, document and data.
        def typed_shading(entry)
          return entry if SHADING_CLASSES.values.any? { |klass| entry.is_a?(klass) }

          fields = entry.is_a?(Eikogram::Pdf::Model::Cos::Dictionary) ? entry.value : entry
          return nil unless fields.is_a?(Hash)

          klass = SHADING_CLASSES[plain(fields[:ShadingType])]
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

        # +value+ with a Reference resolved against the document; Model
        # objects stay wrapped (unlike #plain).
        def resolve(value)
          @document && value.is_a?(Eikogram::Pdf::Model::Reference) ? @document.resolve(value) : value
        end

        # The raw Ruby value behind +value+: References resolved against
        # the document, Model objects unwrapped.
        def plain(value)
          value = resolve(value)
          value.is_a?(Eikogram::Pdf::Model::Object) ? value.value : value
        end

        def dictionary(value)
          resolved = plain(value)
          resolved.is_a?(Hash) ? resolved : nil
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
