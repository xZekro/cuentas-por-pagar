module UserSerializer
  def self.call(u) = { id: u.id, email: u.email, name: u.name, role: u.role }
end
