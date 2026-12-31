#!/usr/bin/env ruby
# Prepares tomorrow's daily note in the Obsidian vault (America/Chicago).
#
# - creates <tomorrow>.md from daily-template.md, or updates it in place
# - adds due recurring tasks, Open Loops (unchecked), and today's unchecked items
# - removes wiki links only from today's unchecked checklist items
# - fills Principle (random, not used in the past 7 days) and Daily Verse
# - keeps an empty or existing Notes section
#
# Usage: ruby prepare.rb [vault-dir]   (defaults to ~/Obsidian/Personal)
#        DAILY_CHECKLIST_TODAY=YYYY-MM-DD ruby prepare.rb [vault-dir]

require "date"

ENV["TZ"] = "America/Chicago"

vault = File.expand_path(ARGV[0] || "~/Obsidian/Personal")
daily_dir = File.join(vault, "daily")
template_path = File.join(daily_dir, "daily-template.md")
backlog_path = File.join(vault, "backlog.md")
recurring_path = File.join(vault, "recurring.md")
principles_path = File.join(vault, "principles.md")

today = Date.iso8601(ENV.fetch("DAILY_CHECKLIST_TODAY", Date.today.to_s))
tomorrow = today + 1
today_path = File.join(daily_dir, "#{today}.md")
tomorrow_path = File.join(daily_dir, "#{tomorrow}.md")

VERSE_LINES = [
  "> Teach me thy way, O LORD; I will walk in thy truth: unite my heart to fear thy name.",
  ">",
  "> I will praise thee, O Lord my God, with all my heart: and I will glorify thy name for evermore.",
  "",
  "Psalm 86:11–12 (KJV)"
].freeze

def read_lines(path)
  raise "#{path} does not exist" unless File.exist?(path)
  File.readlines(path, chomp: true)
end

def write_lines(path, lines)
  content = lines.join("\n") + "\n"
  File.write(path, content) unless File.exist?(path) && File.read(path) == content
end

# Returns the [start, end) line range of a "## <name>" section's body
def section_range(lines, name)
  heading = lines.index { |line| line == "## #{name}" }
  raise "no ## #{name} heading" unless heading
  rest = lines[(heading + 1)..] || []
  offset = rest.index { |line| line.start_with?("#") }
  [heading + 1, offset ? heading + 1 + offset : lines.length]
end

def replace_section(lines, name, body)
  from, to = section_range(lines, name)
  lines[from...to] = body
end

def ensure_section(lines, name)
  lines << "## #{name}" unless lines.include?("## #{name}")
end

# First-level items under "## Open Loops", skipping checked checkboxes
def open_loops(lines)
  found = false
  in_section = false
  items = []
  lines.each do |line|
    if line.start_with?("#")
      found = true if line == "## Open Loops"
      in_section = line == "## Open Loops"
    elsif in_section && line.start_with?("- ") && !line.match?(/\A- \[[xX]\] /)
      items << line
    end
  end
  raise 'no "## Open Loops" heading' unless found
  items
end

# Returns the next date for intervals such as 1d, 2w, 3mo, 1y, or Mon,Wed,Fri
def advance(date, interval)
  weekdays = %w[Sun Mon Tue Wed Thu Fri Sat]
  if interval.match?(/\A(?:Sun|Mon|Tue|Wed|Thu|Fri|Sat)(?:,(?:Sun|Mon|Tue|Wed|Thu|Fri|Sat))*\z/)
    scheduled_days = interval.split(",")
    date += 1
    date += 1 until scheduled_days.include?(weekdays[date.wday])
    return date
  end

  amount, unit = interval.match(/\A([1-9]\d*)(d|w|mo|y)\z/)&.captures
  raise "invalid recurring interval: #{interval}" unless amount

  case unit
  when "d" then date + amount.to_i
  when "w" then date + (amount.to_i * 7)
  when "mo" then date >> amount.to_i
  when "y" then date >> (amount.to_i * 12)
  end
end

def task_text(line)
  match = line.match(/\A- \[[ xX]\] (.*)\z/)
  return match[1] if match
  line.start_with?("- ") ? line[2..] : nil
end

# Returns [due tasks, updated recurring lines, tasks excluded from carryover]. Optional Mode column defaults to fixed.
# Completion mode reschedules from today's note only when its item is checked there.
def recurring_tasks(lines, due_on, today, today_lines)
  header_index = lines.index { |line| line.split("|").map(&:strip).include?("Next Due") }
  raise 'no recurring table with a "Next Due" column' unless header_index

  header = lines[header_index].split("|", -1).map(&:strip)
  task_index = header.index("Task")
  due_index = header.index("Next Due")
  interval_index = header.index("Interval")
  mode_index = header.index("Mode")
  raise 'recurring table must have "Task", "Next Due", and "Interval" columns' unless task_index && due_index && interval_index

  completed_today = []
  if today_lines.include?("## Checklist")
    checklist_from, checklist_to = section_range(today_lines, "Checklist")
    completed_today = today_lines[checklist_from...checklist_to]
                     .select { |line| line.match?(/\A- \[[xX]\] /) }
                     .map { |line| task_text(line).strip }
  end

  tasks = []
  no_carry = []
  updated = lines.dup
  one_time_rows = []
  rows = lines[(header_index + 2)..] || []
  rows.each_with_index do |line, offset|
    columns = line.split("|", -1)
    next unless line.start_with?("|")
    columns.insert(-2, " ") if mode_index && columns.length == header.length - 1
    raise "invalid recurring row: #{line}" unless columns.length == header.length

    row_index = header_index + 2 + offset
    task = columns[task_index].strip
    next_due = Date.iso8601(columns[due_index].strip)
    interval = columns[interval_index].strip
    mode = mode_index ? columns[mode_index].strip : ""
    mode = "fixed" if mode.empty?
    raise "invalid recurring mode: #{mode}" unless %w[fixed completion scheduled].include?(mode)

    original_due = next_due
    if mode == "scheduled"
      raise "scheduled mode requires a repeating interval" if interval == "-"
      no_carry << delink(task)
      next_due = advance(next_due, interval) while next_due < due_on
    elsif mode == "completion" && interval != "-" && completed_today.include?(task)
      next_due = advance(today, interval)
    end

    if next_due <= due_on
      tasks << "- [ ] #{task}"
      if interval == "-"
        one_time_rows << row_index
      elsif mode != "completion"
        next_due = advance(next_due, interval) while next_due <= due_on
      end
    end

    if next_due != original_due
      columns[due_index] = columns[due_index].sub(/\S+/, next_due.to_s)
      updated[row_index] = columns.join("|")
    end
  end

  one_time_rows.reverse_each { |index| updated.delete_at(index) }
  [tasks, updated, no_carry]
end

# Removes obsidian links: [[target]] -> target, [[target|display]] -> display
def delink(line)
  line.gsub(/\[\[([^\]|]+)(?:\|([^\]]+))?\]\]/) { Regexp.last_match(2) || Regexp.last_match(1) }
end

# Top-level bullets and their indented child lines
def principles(lines)
  items = []
  current = nil
  lines.each do |line|
    if line.start_with?("- ")
      current = [line]
      items << current
    elsif current && line.match?(/\A[ \t]+\S/)
      current << line
    else
      current = nil
    end
  end
  items
end

def recent_principles(daily_dir, today)
  recent = []
  (0..6).each do |offset|
    path = File.join(daily_dir, "#{today - offset}.md")
    next unless File.exist?(path)
    lines = read_lines(path)
    next unless lines.include?("## Principle")
    from, to = section_range(lines, "Principle")
    lines[from...to].each { |line| recent << line.strip if line.start_with?("- ") }
  end
  recent
end

def dedup_key(line)
  text = task_text(line)
  text && delink(text).strip
end

# Keeps exactly two blank lines between H2 sections
def normalize_h2_spacing(lines)
  seen_h2 = false
  lines.each_with_object([]) do |line, result|
    if line.start_with?("## ")
      if seen_h2
        result.pop while result.last == ""
        result.concat(["", ""])
      end
      seen_h2 = true
    end
    result << line
  end
end

template_lines = read_lines(template_path)
backlog_items = open_loops(read_lines(backlog_path))

today_exists = File.exist?(today_path)
today_lines = today_exists ? read_lines(today_path) : []
original_today_lines = today_lines.dup
unchecked = []
if today_lines.include?("## Checklist")
  from, to = section_range(today_lines, "Checklist")
  unchecked = today_lines[from...to].select { |line| line.start_with?("- [ ] ") }
  today_lines[from...to] = today_lines[from...to].map do |line|
    line.start_with?("- [ ] ") ? delink(line) : line
  end
end

recurring_items, recurring_lines, no_carry = recurring_tasks(read_lines(recurring_path), tomorrow, today, original_today_lines)
candidates = recurring_items +
             backlog_items.map { |item| "- [ ] #{item.sub(/\A- (?:\[[ xX]\] )?/, "")}" } +
             unchecked.reject { |line| no_carry.include?(dedup_key(line)) }

tomorrow_lines = File.exist?(tomorrow_path) ? read_lines(tomorrow_path) : template_lines
ensure_section(tomorrow_lines, "Checklist")
from, to = section_range(tomorrow_lines, "Checklist")
existing = tomorrow_lines[from...to]
seen = existing.filter_map { |line| dedup_key(line) }
additions = candidates.uniq { |line| dedup_key(line) }.reject { |line| seen.include?(dedup_key(line)) }
insert_at = existing.rindex { |line| !line.strip.empty? }
tomorrow_lines[insert_at ? from + insert_at + 1 : from, 0] = additions

ensure_section(tomorrow_lines, "Notes")
ensure_section(tomorrow_lines, "Principle")
ensure_section(tomorrow_lines, "Daily Verse")

principle_from, principle_to = section_range(tomorrow_lines, "Principle")
if tomorrow_lines[principle_from...principle_to].all? { |line| line.strip.empty? }
  recent = recent_principles(daily_dir, today)
  unused = principles(read_lines(principles_path)).reject do |candidate|
    recent.include?(candidate.first.strip)
  end
  raise "no principle available outside the past seven days" if unused.empty?
  replace_section(tomorrow_lines, "Principle", unused.sample)
end

replace_section(tomorrow_lines, "Daily Verse", VERSE_LINES)
tomorrow_lines = normalize_h2_spacing(tomorrow_lines)

write_lines(tomorrow_path, tomorrow_lines)
write_lines(today_path, today_lines) if today_exists
write_lines(recurring_path, recurring_lines)

puts tomorrow_path
