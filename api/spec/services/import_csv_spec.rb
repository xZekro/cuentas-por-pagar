require "rails_helper"

RSpec.describe PayableInvoices::ImportCsv do
  let!(:supplier) { create(:supplier, rut: "76123450-1") }
  let(:header) { "rut_proveedor;tipo_dte;folio;emision;vencimiento;neto;iva\n" }
  let(:today) { Date.current }

  def row(folio, rut: "76.123.450-1", neto: 100_000, iva: 19_000, emision: today - 2, venc: today + 28, tipo: 33)
    "#{rut};#{tipo};#{folio};#{emision};#{venc};#{neto};#{iva}\n"
  end

  def import(text) = described_class.call(text: text, actor: clerk)

  it "importa todas las filas válidas" do
    created = import(header + row(1) + row(2, neto: 200_000, iva: 38_000))
    expect(created.map(&:folio)).to eq([ 1, 2 ])
    expect(created.first.total_clp).to eq(119_000)
  end

  it "es todo o nada y reporta cada línea con su motivo" do
    text = header + row(1) + row(2, rut: "76123450-9") + row(3, tipo: 61) + row(4, venc: today - 30)
    expect { import(text) }.to raise_error(ApiError) { |e|
      expect(e.code).to eq("import_failed")
      expect(e.details[:errors].map { |x| x[:line] }).to eq([ 3, 4, 5 ])
      expect(e.details[:errors].first[:code]).to eq("invalid_rut")
    }
    expect(PayableInvoice.count).to eq(0)
  end

  it "detecta duplicado exacto contra la base y dentro del mismo archivo" do
    create(:payable_invoice, supplier: supplier, folio: 10)
    expect { import(header + row(10)) }.to raise_error(ApiError) { |e| expect(e.details[:errors].first[:code]).to eq("duplicate_invoice") }
    expect { import(header + row(11) + row(11)) }.to raise_error(ApiError) { |e| expect(e.details[:errors].map { |x| x[:line] }).to eq([ 3 ]) }
    expect(PayableInvoice.where(folio: 11).count).to eq(0)
  end

  it "marca como sospechosas las parecidas, también dentro del archivo" do
    created = import(header + row(20) + row(21))
    expect(created.map(&:duplicate_review)).to eq(%w[none suspected])
  end

  it "rechaza proveedor desconocido, números con formato dudoso y fechas no ISO" do
    expect { import(header + row(1, rut: "11111111-1")) }.to raise_error(ApiError) { |e| expect(e.details[:errors].first[:code]).to eq("unknown_supplier") }
    expect { import(header + row(1, neto: "1.190,50")) }.to raise_error(ApiError) { |e| expect(e.details[:errors].first[:code]).to eq("invalid_number") }
    expect { import(header + "76123450-1;33;5;07/12/2026;08/01/2027;100;19\n") }.to raise_error(ApiError) { |e| expect(e.details[:errors].first[:code]).to eq("invalid_date") }
  end

  it "valida columnas, archivo vacío y tope de filas; acepta coma como separador" do
    expect { import("rut_proveedor;folio\n1;2\n") }.to raise_error(ApiError) { |e| expect(e.code).to eq("missing_columns") }
    expect { import("  ") }.to raise_error(ApiError) { |e| expect(e.code).to eq("empty_file") }
    expect { import(header + (1..501).map { |i| row(i) }.join) }.to raise_error(ApiError) { |e| expect(e.code).to eq("too_many_rows") }
    expect(import(header.tr(";", ",") + row(30).tr(";", ",")).size).to eq(1)
  end
end
