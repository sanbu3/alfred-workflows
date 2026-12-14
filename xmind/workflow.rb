# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'rexml/document'
require 'securerandom'
require 'tmpdir'

TEMPLATE = File.join(__dir__, 'template')
DESTINATION = File.expand_path(ENV.fetch('xmind_folder', '').strip.sub(/\A\z/, '~/Documents/Xmind'))
HOME_DIR = Dir.home
CACHE_DIR = ENV.fetch('alfred_workflow_cache', '')
SEARCH_FIELDS = %w[title labels notes hyperlink].freeze

def display_path(path)
  path.start_with?("#{HOME_DIR}/") ? path.sub(HOME_DIR, '~') : path
end

def normalize(text)
  text.unicode_normalize(:nfc).downcase
end

def split_input(input)
  directory, separator, query = input.strip.rpartition('/')
  return [nil, query] if separator.empty?

  directory = '/' if directory.empty?
  [File.expand_path(directory, HOME_DIR), query.strip]
end

def map_paths(folder = nil)
  if folder
    return [] unless File.exist?(folder)
    raise '路径指向文件，请指定文件夹。' unless File.directory?(folder)

    return Dir.children(folder).map { |entry| File.join(folder, entry) }.select do |path|
      File.extname(path).casecmp?('.xmind') && File.file?(path)
    end
  end

  indexed, = Open3.capture2('/usr/bin/mdfind', '-0', 'kMDItemFSName == "*.xmind"c')
  paths = indexed.force_encoding('UTF-8').split("\0")
  if File.directory?(DESTINATION)
    paths.concat(Dir.children(DESTINATION).map { |entry| File.join(DESTINATION, entry) })
  end

  paths.uniq.select do |path|
    path.valid_encoding? && File.extname(path).casecmp?('.xmind') &&
      !path.match?(%r{/(?:\.Trash|\.Trashes|Library/Caches)/}) &&
      !path.start_with?(File.join(HOME_DIR, 'Library/Application Support/Xmind/')) &&
      File.file?(path)
  end
end

def archive_entry(path, entry)
  output, status = Open3.capture2('/usr/bin/unzip', '-p', path, entry, err: File::NULL)
  output.force_encoding('UTF-8').scrub if status.success?
end

def visible_strings(value, output, include_strings = false)
  case value
  when Hash
    value.each { |key, child| visible_strings(child, output, include_strings || SEARCH_FIELDS.include?(key)) }
  when Array
    value.each { |child| visible_strings(child, output, include_strings) }
  when String
    output << value if include_strings
  end
end

def map_text(path)
  content = archive_entry(path, 'content.json')
  if content
    begin
      strings = []
      visible_strings(JSON.parse(content, max_nesting: false), strings)
      return normalize(strings.join("\n"))
    rescue JSON::ParserError, SystemStackError
      # A legacy XML copy may still be readable.
    end
  end

  legacy = archive_entry(path, 'content.xml')
  return '' unless legacy

  document = REXML::Document.new(legacy)
  strings = REXML::XPath.match(document, '//*[local-name()="title" or local-name()="label" or local-name()="plain"]')
  normalize(strings.map(&:text).compact.join("\n"))
rescue REXML::ParseException, RuntimeError, SystemStackError, SystemCallError
  ''
end

def cached_text(paths, scoped)
  cache_file = File.join(CACHE_DIR, 'map-text-v1.json') unless CACHE_DIR.empty?
  previous = begin
    cache_file && File.file?(cache_file) ? JSON.parse(File.read(cache_file)) : {}
  rescue JSON::ParserError, SystemCallError
    {}
  end

  current = scoped ? previous.dup : {}
  paths.each do |path|
    begin
      stat = File.stat(path)
      fingerprint = [stat.ino, stat.size, stat.mtime.to_i, stat.mtime.nsec, stat.ctime.to_i, stat.ctime.nsec]
      item = previous[path]
      current[path] = item && item[0] == fingerprint ? item : [fingerprint, map_text(path)]
    rescue SystemCallError
      next
    end
  end

  if cache_file && current != previous
    begin
      FileUtils.mkdir_p(CACHE_DIR)
      Dir.mktmpdir('index-', CACHE_DIR) do |scratch|
        pending = File.join(scratch, 'index.json')
        File.write(pending, JSON.generate(current))
        File.rename(pending, cache_file)
      end
    rescue SystemCallError
      # Search results remain usable when the cache cannot be written.
    end
  end
  current
end

def map_name(input)
  name = input.strip.sub(/\.xmind\z/i, '').strip.unicode_normalize(:nfc)
  raise '文件名不能以点开头，也不能包含 /、: 或控制字符。' if name.match?(/\A\.|[\/:[:cntrl:]]/)
  raise '文件名太长，请缩短后重试。' if name.bytesize > 235

  name
end

def argument(action, value)
  JSON.generate('action' => action, 'value' => value)
end

def candidate_name(name, number)
  number == 1 ? "#{name}.xmind" : "#{name} (#{number}).xmind"
end

def next_number(name, paths, destination, start = 1)
  used = paths.map { |path| normalize(File.basename(path)) }.to_h { |filename| [filename, true] }
  number = start
  loop do
    filename = candidate_name(name, number)
    path = File.join(destination, filename)
    return number unless used[normalize(filename)] || File.symlink?(path) || File.exist?(path)

    number += 1
  end
end

def filter(input)
  folder, term = split_input(input)
  destination = folder || DESTINATION
  query = term.sub(/\.xmind\z/i, '').strip
  return [{ title: '输入关键词或文件名', subtitle: '搜索导图标题、主题、备注和标签', valid: false }] if query.empty? && !folder

  needle = normalize(query)
  paths = map_paths(folder)
  content = cached_text(paths, folder)
  ranked = paths.map do |path|
    basename = normalize(File.basename(path, File.extname(path)))
    if basename == needle
      [0, path]
    elsif basename.start_with?(needle)
      [1, path]
    elsif basename.include?(needle)
      [2, path]
    elsif content.dig(path, 1)&.include?(needle)
      [3, path]
    end
  end.compact

  rows = ranked.sort_by { |rank, path| [rank, File.dirname(path) == destination ? 0 : 1, path] }.map do |rank, path|
    reason = rank == 3 ? '内容匹配' : '文件名匹配'
    { title: File.basename(path), subtitle: "#{reason} · #{display_path(File.dirname(path))}",
      arg: argument('open', path), icon: { type: 'fileicon', path: path } }
  end

  if query.empty?
    return rows unless rows.empty?

    return [{ title: '输入文件名以新建导图', subtitle: display_path(destination), valid: false }]
  end

  begin
    name = map_name(term)
  rescue RuntimeError => error
    return rows.empty? ? [{ title: error.message, valid: false }] : rows
  end
  filename = candidate_name(name, next_number(name, paths, destination))
  rows << { title: "新建「#{filename}」", subtitle: "保存到 #{display_path(destination)}，并用 Xmind 打开",
            arg: argument('create', input.strip) }
end

def create_map(input)
  folder, term = split_input(input)
  destination = folder || DESTINATION
  name = map_name(term)
  raise '请输入文件名。' if name.empty?

  FileUtils.mkdir_p(destination)
  Dir.mktmpdir('.xmind-', destination) do |scratch|
    content = JSON.parse(File.read(File.join(TEMPLATE, 'content.json')))
    sheet = content.fetch(0)
    sheet['id'] = SecureRandom.uuid
    sheet['rootTopic']['id'] = SecureRandom.uuid
    sheet['rootTopic']['title'] = name
    File.write(File.join(scratch, 'content.json'), JSON.generate(content))
    %w[metadata.json manifest.json].each { |file| FileUtils.cp(File.join(TEMPLATE, file), scratch) }

    archive = File.join(scratch, 'map.xmind')
    unless system('/usr/bin/zip', '-q', archive, 'content.json', 'metadata.json', 'manifest.json', chdir: scratch)
      raise '无法生成 Xmind 文件。'
    end

    paths = map_paths(folder)
    number = next_number(name, paths, destination)
    loop do
      path = File.join(destination, candidate_name(name, number))
      begin
        File.link(archive, path)
        return path
      rescue Errno::EEXIST
        number = next_number(name, paths, destination, number + 1)
      end
    end
  end
end

def filter_output(input)
  puts JSON.generate(items: filter(input))
rescue StandardError => error
  puts JSON.generate(items: [{ title: error.message, valid: false }])
end

def perform(payload)
  request = JSON.parse(payload)
  action = request.fetch('action')
  value = request.fetch('value')
  case action
  when 'create'
    path = create_map(value)
  when 'open'
    path = value
    raise '文件已移动或删除，请重新搜索。' unless File.file?(path)
  else
    raise '无法识别该操作。'
  end

  _, error, status = Open3.capture3('/usr/bin/open', '-b', 'net.xmind.vana.app', path)
  return if status.success?

  detail = action == 'create' ? "已保存到 #{display_path(path)}，但 Xmind 未能打开。" : 'Xmind 未能打开文件。'
  warn error
  puts detail
rescue StandardError => error
  puts "操作失败：#{error.message}"
end

mode, input = ARGV
mode == 'filter' ? filter_output(input.to_s) : perform(input.to_s)
