-- Cotizaciones: categorías, días extra, descuento por ítem y % de IVA guardado.
-- Los montos pasan de Decimal(10,2) a Decimal(14,2): en pesos colombianos
-- 10,2 topaba en ~100 millones.

-- AlterTable
ALTER TABLE "quotations" ADD COLUMN "taxRate" DECIMAL(5,2) NOT NULL DEFAULT 19,
ALTER COLUMN "subtotal" SET DATA TYPE DECIMAL(14,2),
ALTER COLUMN "tax" SET DATA TYPE DECIMAL(14,2),
ALTER COLUMN "discount" SET DATA TYPE DECIMAL(14,2),
ALTER COLUMN "total" SET DATA TYPE DECIMAL(14,2);

-- Las cotizaciones existentes no guardaban el %: se deduce de lo cobrado.
UPDATE "quotations"
SET "taxRate" = ROUND("tax" * 100 / ("subtotal" - "discount"), 2)
WHERE "subtotal" - "discount" > 0;

-- AlterTable
ALTER TABLE "quotation_items" ADD COLUMN "category" TEXT,
ADD COLUMN "extraDays" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN "extraDayPrice" DECIMAL(14,2) NOT NULL DEFAULT 0,
ADD COLUMN "discountPercent" DECIMAL(5,2) NOT NULL DEFAULT 0,
ADD COLUMN "subtotal" DECIMAL(14,2) NOT NULL DEFAULT 0,
ALTER COLUMN "unitPrice" SET DATA TYPE DECIMAL(14,2),
ALTER COLUMN "total" SET DATA TYPE DECIMAL(14,2);

-- Sin descuento previo, el subtotal de los ítems viejos es su total.
UPDATE "quotation_items" SET "subtotal" = "total";
