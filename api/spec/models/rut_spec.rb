require "rails_helper"

RSpec.describe Rut do
  it "normaliza puntos, guion y mayúsculas" do
    expect(Rut.parse("76.123.450-1").to_s).to eq("76123450-1")
    expect(Rut.parse("76123450 1").to_s).to eq("76123450-1")
  end

  it "calcula el dígito verificador con módulo 11 (casos conocidos, incluye K y 0)" do
    { "12345678" => "5", "11111111" => "1", "76123450" => "1", "20000003" => "K", "10000004" => "0" }.each do |body, dv|
      expect(Rut.dv_for(body)).to eq(dv), "#{body} debería terminar en #{dv}"
    end
    expect(Rut.parse("20000003-k").to_s).to eq("20000003-K")
  end

  it "rechaza dígito verificador malo, largo raro y basura" do
    [ "12345678-4", "123-4", "abcdefgh-1", "", nil, "76123450-12" ].each { |bad| expect(Rut.parse(bad)).to be_nil }
  end
end
