# A small press queue.
class Press
  attr_reader :jobs

  def initialize(name)
    @name = name
    @jobs = []
  end

  def enqueue(job)
    @jobs << job unless job.nil?
    self
  end

  def empty? = @jobs.empty?
end

press = Press.new("North").enqueue(:proof).enqueue(:print)
puts "#{press.jobs.size} jobs queued"
