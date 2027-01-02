# frozen_string_literal: true
# lib/generators/project_assistant/shared/generator_injection_helper.rb
#
# Regex-based injection primitives for retrofitting a non-standard action
# pair (e.g. import/create_import, copy/create_copies) onto an existing,
# already-generated controller/routes.rb. Nothing here is import- or
# copy-specific; only what each caller passes in (the route concern,
# before_action method list) varies. Assumes the including generator
# defines its own `routes_path`.
module ProjectAssistant
  module Shared
    module GeneratorInjectionHelper
      # A resources line: one or more names, then any options, then an
      # optional block opener.
      RESOURCES_LINE = /^(?<indent>[ \t]*)resources (?<names>:\w+(?:,\s*:\w+)*)(?<opts>,[^\n]*?)?(?<block>\s+do)?[ \t]*$/

      def routes_section(content_or_context, context = nil)
        # Called either as routes_section(full_content, context) or
        # routes_section(context) (reads the file itself) - see call sites.
        content, ctx = context ? [content_or_context, context] : [File.read(routes_path), content_or_context]
        case ctx
        when "project"
          content[/^\s*resources :projects\b[^\n]*\bdo\b.*?^\s*end # project nested routes\s*$/m]
        when "discipline"
          content[/^\s*resources :disciplines, shallow: true, only: \[\] do\b.*?^\s*end # discipline nested routes\s*$/m]
        end
      end

      # Adds a route concern (e.g. :importable - see the concerns at the
      # top of config/routes.rb) to the first `resources` line in
      # section_text that names plural. A line naming several resources
      # (`resources :a, :plural, only: [:index]`) is split so only plural
      # gets the concern; one with a block can't be split, so it's left for
      # editing by hand. Returns [rewritten_text, true] on success (or if
      # the concern is already there), [section_text, false] if no usable
      # line was found.
      def add_route_concern(section_text, plural, concern)
        lines = section_text.lines
        index = lines.index do |line|
          (m = line.match(RESOURCES_LINE)) && resource_names(m).include?(plural.to_s)
        end
        return [section_text, false] unless index

        m = lines[index].match(RESOURCES_LINE)
        names = resource_names(m)
        opts = with_route_concern(m[:opts].to_s, concern)
        if names.size == 1
          lines[index] = "#{m[:indent]}resources :#{plural}#{opts}#{m[:block]}\n"
        else
          return [section_text, false] if m[:block]

          others = (names - [plural.to_s]).map { |name| ":#{name}" }.join(", ")
          lines[index] = "#{m[:indent]}resources #{others}#{m[:opts]}\n" \
                         "#{m[:indent]}resources :#{plural}#{opts}\n"
        end
        [lines.join, true]
      end

      def resource_names(match)
        match[:names].split(/,\s*/).map { |name| name.delete_prefix(":") }
      end

      # opts with concern added to its concerns: option - written as a
      # symbol when it's the only one, %i[...] when there are several.
      def with_route_concern(opts, concern)
        current = if (list = opts[/concerns:\s*%i\[([^\]]*)\]/, 1])
          list.split
        elsif (single = opts[/concerns:\s*:(\w+)/, 1])
          [single]
        end
        return "#{opts}, concerns: :#{concern}" unless current
        return opts if current.include?(concern.to_s)

        opts.sub(/concerns:\s*(%i\[[^\]]*\]|:\w+)/, "concerns: %i[#{(current + [concern.to_s]).join(' ')}]")
      end

      # The line the scaffold and tagable index templates end their action
      # buttons with.
      INDEX_BUTTONS_MARKER = "<%# Index action buttons - generator insertion point %>"

      # Inserts erb on the lines above the index view's buttons marker, at
      # the marker's indentation. Returns [rewritten_content, true], or
      # [content, false] when there's no marker.
      def insert_before_index_buttons_marker(content, erb)
        match = content.match(/^([ \t]*)#{Regexp.escape(INDEX_BUTTONS_MARKER)}[ \t]*$/)
        return [content, false] unless match
        [content.sub(match[0]) { "#{pad_lines(erb, match[1])}#{match[0]}" }, true]
      end

      def pad_lines(text, prefix)
        text.lines.map { |l| l.strip.empty? ? l : "#{prefix}#{l}" }.join
      end

      # Extends an existing `before_action :method, only: [...]` (or
      # `%i[...]`) line's action list to also cover every name in
      # `actions` (e.g. %w[import create_import]), in place - never adds a
      # second before_action for the same method name (Rails' callback
      # system replaces an earlier registration entirely rather than
      # adding a second independent filter, confirmed directly - a method
      # registered under only: %i[a] then again under only: %i[b] never
      # ran for :a, only for :b). If the method has no :only clause at
      # all, it already runs for every action - left untouched. Returns
      # [new_content, true] if an existing registration was found
      # (extended or already-covered), or [content, false] if the method
      # isn't registered at all, so the caller knows to add a fresh line
      # for it.
      def extend_before_action(content, method, actions)
        # No \b after the escaped method name: for a bang method like
        # require_project!, the character before \b (!) and the one after
        # (usually a comma) are both non-word characters, so \b never
        # matches there at all - confirmed directly. The escaped name is
        # already unambiguous without it.
        pattern = /^([ \t]*)before_action :#{Regexp.escape(method)}(?=[,\s])([^\n]*)\n/
        m = content.match(pattern)
        return [content, false] unless m

        indent, rest = m[1], m[2]
        new_rest =
          if rest =~ /only:\s*%i\[([^\]]*)\]/
            items = ($1.split(/\s+/).reject(&:empty?) + actions).uniq
            rest.sub(/only:\s*%i\[[^\]]*\]/, "only: %i[#{items.join(' ')}]")
          elsif rest =~ /only:\s*\[([^\]]*)\]/
            items = ($1.split(",").map(&:strip).reject(&:empty?) + actions.map { |a| ":#{a}" }).uniq
            rest.sub(/only:\s*\[[^\]]*\]/, "only: [#{items.join(', ')}]")
          end

        return [content, true] if new_rest.nil? # no :only clause - already covers every action

        [content.sub(pattern) { "#{indent}before_action :#{method}#{new_rest}\n" }, true]
      end

      def abort_with(errors)
        return if errors.empty?
        say_status :error, "Validation failed:", :red
        errors.each { |e| say_status :error, "  - #{e}", :red }
        raise Thor::Error, "Aborting generator"
      end
    end
  end
end
