# RUT chileno como objeto de valor: normaliza a "12345678-5" y valida el dígito verificador (módulo 11).
class Rut
  attr_reader :body, :dv

  def self.parse(text)
    clean = text.to_s.gsub(/[.\s-]/, "").upcase
    return nil unless clean.match?(/\A\d{7,8}[\dK]\z/)
    rut = new(clean[0..-2], clean[-1])
    rut.valid? ? rut : nil
  end

  def self.dv_for(body)
    sum = body.to_s.reverse.each_char.each_with_index.sum { |d, i| d.to_i * (2 + i % 6) }
    r = 11 - (sum % 11)
    { 11 => "0", 10 => "K" }.fetch(r, r.to_s)
  end

  def initialize(body, dv)
    @body, @dv = body, dv
  end

  def valid? = Rut.dv_for(body) == dv

  def to_s = "#{body}-#{dv}"
end
