-- Convert Hologic SCO to BTO conversion for digital tomosynthesis mammography
-- Includes GITT Binary Unpacking, Per-Frame Functional Groups, and GSPS Coordinate Scaling
-- Written and donated by Ricky Trumper

-- 20261222	mvh	Included in Conquest release (unchanged and untested)

-- =========================================================================
-- HELPER FUNCTIONS
-- =========================================================================
local function copyIfExists(src, dst, group, element, targetGroup, targetElement)
  local val = Data:GetVR(group, element)
  if val ~= nil then
    Data:SetVR(targetGroup or group, targetElement or element, val)
  end
end

local function contains(str, sub)
  return str ~= nil and string.find(string.upper(str), string.upper(sub), 1, true) ~= nil
end

-- Unpack little-endian IEEE 754 32-bit float from raw binary string
local function readFloatLE(bytes, offset)
  if not bytes or #bytes < offset + 3 then return nil end
  local b1, b2, b3, b4 = string.byte(bytes, offset, offset + 3)
  local sign = (b4 >= 128) and -1 or 1
  local exp = ((b4 % 128) * 2) + math.floor(b3 / 128)
  local mant = ((b3 % 128) * 65536) + (b2 * 256) + b1
  if exp == 0 then
    if mant == 0 then return 0.0 end
    return sign * math.ldexp(mant / 8388608, -126)
  elseif exp == 255 then
    return nil -- NaN or Infinity
  end
  return sign * math.ldexp(1 + (mant / 8388608), exp - 127)
end

-- Parse Hologic GITT Private Header (0019,1000) or fallback standard/private tags
local function parseHologicGITT(src)
  local info = {
    sliceThickness = tonumber(src.SliceThickness) or 1.0,
    pixelSpacingX = 0.07,
    pixelSpacingY = 0.07,
    tomoAngle = 15.0
  }

  -- Extract Pixel Spacing (0028,0030) or Imager Pixel Spacing (0018,1164)
  local ps = src.PixelSpacing or src.ImagerPixelSpacing
  if ps then
    local x, y = string.match(tostring(ps), "([%d%.]+)\\([%d%.]+)")
    if x and y then
      info.pixelSpacingX = tonumber(x)
      info.pixelSpacingY = tonumber(y)
    end
  end

  -- Check Hologic Private GITT Binary Header (0019,1000)
  local gittRaw = src:GetVR(0x0019, 0x1000)
  if gittRaw and type(gittRaw) == "string" and #gittRaw >= 64 then
    -- Locate 'GITT' magic signature
    local magicPos = string.find(gittRaw, "GITT", 1, true)
    if magicPos then
      -- Standard Hologic GITT v2/v3 header offsets relative to magic signature
      local st = readFloatLE(gittRaw, magicPos + 24)
      local ang = readFloatLE(gittRaw, magicPos + 32)
      if st and st > 0.1 and st < 10.0 then
        info.sliceThickness = st
      end
      if ang and ang > 1.0 and ang < 60.0 then
        info.tomoAngle = ang
      end
    end
  end

  -- Fallback to Hologic private ASCII tags if present
  local privAngle = src:GetVR(0x0019, 0x108A)
  if privAngle and tonumber(privAngle) then
    info.tomoAngle = tonumber(privAngle)
  end

  return info
end

-- =========================================================================
-- 1. VALIDATION RULES
-- =========================================================================
local sopClass = Data.SOPClassUID or ""
local manufacturer = Data.Manufacturer or ""
local seriesDesc = Data.SeriesDescription or ""
local seriesNum = tostring(Data.SeriesNumber or "")

if not contains(manufacturer, "HOLOGIC") then
  return
end

local isValidImageSOP = (
  sopClass == "1.2.840.10008.5.1.4.1.1.1.2.1" or
  sopClass == "1.2.840.10008.5.1.4.1.1.1.2" or
  sopClass == "1.2.840.10008.5.1.4.1.1.7"
)
local isGSPS = (sopClass == "1.2.840.10008.5.1.4.1.1.11.1")

local paddedSeries = string.format("%08d", tonumber(seriesNum) or 0)
local _, g2 = string.match(paddedSeries, "^()(%d%d)%d%d%d%d%d$")
local isReconSeries = contains(seriesDesc, "Tomosynthesis Reconstruction") or (g2 == "31" or g2 == "07")

-- =========================================================================
-- 2. MAIN IMAGE CONVERSION (Secondary Capture / MG -> Standard BTO)
-- =========================================================================
if isValidImageSOP and isReconSeries then
  local newObj = DicomObject:new()
  local gitt = parseHologicGITT(Data)
  local numFrames = tonumber(Data.NumberOfFrames) or 1

  -- Whitelisted Tags (CopyIfExists)
  local copyList = {
    {0x0010,0x0010}, {0x0010,0x0020}, {0x0010,0x0021}, {0x0010,0x0030}, {0x0010,0x0040},
    {0x0010,0x1000}, {0x0008,0x0020}, {0x0008,0x0030}, {0x0008,0x0050}, {0x0008,0x0090},
    {0x0008,0x1030}, {0x0008,0x1060}, {0x0010,0x1010}, {0x0020,0x000D}, {0x0020,0x0010},
    {0x0008,0x1110}, {0x0008,0x1032}, {0x0008,0x0021}, {0x0008,0x0031}, {0x0008,0x0060},
    {0x0008,0x1070}, {0x0008,0x1111}, {0x0018,0x0015}, {0x0018,0x1030}, {0x0040,0x0275},
    {0x0040,0x0253}, {0x0040,0x0244}, {0x0040,0x0245}, {0x0040,0x0254}, {0x0040,0x0260},
    {0x0020,0x0052}, {0x0008,0x0070}, {0x0008,0x1090}, {0x0018,0x1000}, {0x0018,0x1020},
    {0x0008,0x0080}, {0x0008,0x0081}, {0x0008,0x1010}, {0x0008,0x1040}, {0x0028,0x0120},
    {0x0008,0x0014}, {0x0028,0x0100}, {0x0028,0x0101}, {0x0028,0x0102}, {0x0028,0x0002},
    {0x0028,0x0301}, {0x0028,0x2110}, {0x0020,0x4000}, {0x0028,0x0300}, {0x2050,0x0020},
    {0x0028,0x0103}, {0x0028,0x0121}, {0x0040,0x0555}, {0x0054,0x0220}, {0x0028,0x1300},
    {0x0028,0x1350}, {0x0008,0x0005}, {0x0008,0x0201}, {0x0020,0x0013}, {0x0008,0x0023},
    {0x0008,0x0033}, {0x0020,0x0020}, {0x0008,0x0096}, {0x0008,0x1048}, {0x0008,0x1049},
    {0x0008,0x1062}, {0x0008,0x1080}, {0x0008,0x1084}, {0x0008,0x1120}, {0x0010,0x0032},
    {0x0010,0x1001}, {0x0010,0x1002}, {0x0010,0x2160}, {0x0010,0x2180}, {0x0010,0x21B0},
    {0x0010,0x2201}, {0x0010,0x2202}, {0x0010,0x2203}, {0x0010,0x2292}, {0x0010,0x2293},
    {0x0010,0x2294}, {0x0010,0x2297}, {0x0010,0x2298}, {0x0010,0x2299}, {0x0010,0x4000},
    {0x0012,0x0062}, {0x0012,0x0063}, {0x0012,0x0064}, {0x0038,0x0010}, {0x0038,0x0011},
    {0x0038,0x0060}, {0x0038,0x0061}, {0x0038,0x0062}, {0x0088,0x0200},
    {0x0028,0x0010}, {0x0028,0x0011}, {0x0028,0x0008}, {0x7FE0,0x0010}
  }

  for _, tag in ipairs(copyList) do
    copyIfExists(Data, newObj, tag, tag)
  end

  -- Copy Private Group 0019 (0000 to 2000)
  for elem = 0x0000, 0x2000 do
    copyIfExists(Data, newObj, 0x0019, elem)
  end

  -- Static BTO Assignments
  newObj.SeriesInstanceUID               = (Data.SeriesInstanceUID or "") .. ".1"
  newObj.SOPInstanceUID                  = (Data.SOPInstanceUID or "") .. ".1"
  newObj.SOPClassUID                     = "1.2.840.10008.5.1.4.1.1.13.1.3"
  newObj.SeriesNumber                    = "73200000"
  newObj.Laterality                      = ""
  newObj.ImageType                       = "DERIVED\\PRIMARY\\TOMOSYNTHESIS\\NONE"
  newObj.PixelPresentation               = "MONOCHROME"
  newObj.VolumetricProperties            = "VOLUME"
  newObj.VolumeBasedCalculationTechnique = "MAX_IP"
  newObj.PhotometricInterpretation       = "MONOCHROME2"
  newObj.PresentationIntentType          = "PRODUCT"

  -- Shared Functional Groups Sequence (5200,9229)
  newObj.SharedFunctionalGroupsSequence = {}
  local sfg = newObj.SharedFunctionalGroupsSequence

  -- Pixel Measures Sequence (0028,9110) populated from GITT / Imager spacing
  sfg.PixelMeasuresSequence = {
    PixelSpacing = string.format("%.4f\\%.4f", gitt.pixelSpacingY, gitt.pixelSpacingX),
    SliceThickness = string.format("%.2f", gitt.sliceThickness),
    SpacingBetweenSlices = string.format("%.2f", gitt.sliceThickness)
  }

  -- Plane Orientation Sequence (0020,9116)
  sfg.PlaneOrientationSequence = {}
  if Data.ImageOrientationPatient then
    copyIfExists(Data, sfg.PlaneOrientationSequence, 0x0020, 0x0037)
  else
    sfg.PlaneOrientationSequence.ImageOrientationPatient = "1\\0\\0\\0\\1\\0"
  end

  -- Derivation Image Sequence (0008,9124)
  sfg.DerivationImageSequence = {}
  sfg.DerivationImageSequence.DerivationCodeSequence = {
    CodeValue = "113072",
    CodingSchemeDesignator = "DCM",
    CodeMeaning = "Multiplanar reformatting"
  }

  -- Frame Anatomy Sequence (0020,9071)
  sfg.FrameAnatomySequence = {}
  copyIfExists(Data, sfg.FrameAnatomySequence, 0x0020, 0x0060, 0x0020, 0x9072)
  sfg.FrameAnatomySequence.AnatomicRegionSequence = {
    CodeValue = "T-04000",
    CodingSchemeDesignator = "SRT",
    CodeMeaning = "Breast"
  }

  -- Pixel Value Transformation Sequence (0028,9145)
  sfg.PixelValueTransformationSequence = {
    RescaleIntercept = "0",
    RescaleSlope = "1",
    RescaleType = "US"
  }

  -- Frame VOI LUT Sequence (0028,9132)
  sfg.FrameVOILUTSequence = {}
  copyIfExists(Data, sfg.FrameVOILUTSequence, 0x0028, 0x1050)
  copyIfExists(Data, sfg.FrameVOILUTSequence, 0x0028, 0x1051)
  copyIfExists(Data, sfg.FrameVOILUTSequence, 0x0028, 0x1055)

  -- Per-Frame Functional Groups Sequence (5200,9230)
  -- Reconstructs Z-axis slice positions using GITT slice thickness
  newObj.PerFrameFunctionalGroupsSequence = {}
  for f = 0, numFrames - 1 do
    local zPos = f * gitt.sliceThickness
    newObj.PerFrameFunctionalGroupsSequence[f] = {
      PlanePositionSequence = {
        ImagePositionPatient = string.format("0.0\\0.0\\%.2f", zPos)
      },
      FrameContentSequence = {
        StackID = "1",
        InStackPositionNumber = tostring(f + 1),
        DimensionIndexValues = string.format("1\\%d", f + 1)
      }
    }
  end

  -- X-Ray 3D Acquisition Sequence (0018,9507)
  newObj.XRay3DAcquisitionSequence = {}
  local acq = newObj.XRay3DAcquisitionSequence
  acq.FieldOfViewShape = "RECTANGLE"
  acq.DetectorType = "DIGITAL_DETECTOR"
  acq.FilterType = "STRIP"
  acq.AcquisitionDateTime = (Data.AcquisitionDate or "") .. (Data.AcquisitionTime or "")
  acq.TomoAngle = string.format("%.2f", gitt.tomoAngle)

  if Data.XRayTubeCurrentInuA then
    acq.XRayTubeCurrentInmA = string.format("%.3f", tonumber(Data.XRayTubeCurrentInuA) * 0.001)
  end
  if Data.ExposureInuAs then
    acq.ExposureInmAs = string.format("%.3f", tonumber(Data.ExposureInuAs) * 0.001)
  end
  copyIfExists(Data, acq, 0x0018, 0x1151, 0x0018, 0x9330)

  if Data:GetVR(0x0018, 0x11A4) then
-- Use code with caution.
copyIfExists(Data, acq, 0x0018, 0x11A4)
else
copyIfExists(Data, acq, 0x0019, 0x1026, 0x0018, 0x11A4)
end
Data = newObj
-- =========================================================================
-- 3. GSPS PRESENTATION STATE CONVERSION & COORDINATE SCALING (AdjustPoints)
-- =========================================================================
elseif isGSPS then
Data.SeriesDescription = "SecurView GSPS (converted)"
Data.SOPInstanceUID    = (Data.SOPInstanceUID or "") .. ".1"
Data.SeriesInstanceUID = (Data.SeriesInstanceUID or "") .. ".1"
local vTag = Data:GetVR(0x0019, 0x1001)
if vTag == "V2" then
Data:SetVR(0x0019, 0x1001, "V3")
Data:SetVR(0x0019, 0x0010, "HOLOGIC, Inc.")
end
-- Build lookup table for Displayed Area Selection (0070,005A) scaling ratios per frame/image
local scaleLookup = {}
if Data.DisplayedAreaSelectionSequence then
for i = 0, #Data.DisplayedAreaSelectionSequence - 1 do
local das = Data.DisplayedAreaSelectionSequence[i]
local tlhc = das.DisplayedAreaTopLeftHandCorner
local brhc = das.DisplayedAreaBottomRightHandCorner
-- Hologic SecurView stores native detector coordinates in Displayed Area;
-- calculate offset & normalization if TLHC is non-1,1
if tlhc and brhc then
local x1, y1 = string.match(tostring(tlhc), "([%-?%d]+)\([%-?%d]+)")
local x2, y2 = string.match(tostring(brhc), "([%-?%d]+)\([%-?%d]+)")
if x1 and y1 and x2 and y2 then
scaleLookup[i] = {
offsetX = tonumber(x1) - 1,
offsetY = tonumber(y1) - 1,
width   = tonumber(x2) - tonumber(x1) + 1,
height  = tonumber(y2) - tonumber(y1) + 1
}
end
end
end
end
-- Update Referenced Series Sequence (0008,1115)
if Data.ReferencedSeriesSequence then
for i = 0, #Data.ReferencedSeriesSequence - 1 do
local refSeries = Data.ReferencedSeriesSequence[i]
if refSeries.ReferencedImageSequence then
local hasSC = false
for j = 0, #refSeries.ReferencedImageSequence - 1 do
local refImg = refSeries.ReferencedImageSequence[j]
if refImg.ReferencedSOPClassUID == "1.2.840.10008.5.1.4.1.1.7" then
hasSC = true
refImg.ReferencedSOPClassUID = "1.2.840.10008.5.1.4.1.1.13.1.3"
refImg.ReferencedSOPInstanceUID = (refImg.ReferencedSOPInstanceUID or "") .. ".1"
end
end
if hasSC then
refSeries.SeriesInstanceUID = (refSeries.SeriesInstanceUID or "") .. ".1"
end
end
end
end
-- Update Graphic Annotation Sequence (0070,0001) & Adjust Graphic Data Coordinates
if Data.GraphicAnnotationSequence then
for i = 0, #Data.GraphicAnnotationSequence - 1 do
local gas = Data.GraphicAnnotationSequence[i]
local isConvertedTomo = false
if gas.ReferencedImageSequence then
for j = 0, #gas.ReferencedImageSequence - 1 do
local refImg = gas.ReferencedImageSequence[j]
if refImg.ReferencedSOPClassUID == "1.2.840.10008.5.1.4.1.1.7" then
isConvertedTomo = true
local frameNum = refImg.ReferencedFrameNumber
if frameNum and vTag == "V2" then
refImg:SetVR(0x0009, 0x0010, "HOLOGIC, Inc.")
refImg:SetVR(0x0009, 0x1001, tostring(frameNum))
refImg.ReferencedFrameNumber = nil
elseif frameNum then
refImg:SetVR(0x0009, 0x1001, tostring(tonumber(frameNum) + 1))
end
refImg.ReferencedSOPClassUID = "1.2.840.10008.5.1.4.1.1.13.1.3"
refImg.ReferencedSOPInstanceUID = (refImg.ReferencedSOPInstanceUID or "") .. ".1"
end
end
end
-- AdjustPoints: Translate/normalize GraphicObjectSequence (0070,0009) coordinates
if isConvertedTomo and gas.GraphicObjectSequence then
local area = scaleLookup[i] or scaleLookup[0]
for k = 0, #gas.GraphicObjectSequence - 1 do
local gObj = gas.GraphicObjectSequence[k]
local units = gObj.GraphicAnnotationUnits or "PIXEL"
local gData = gObj.GraphicData
if gData and units == "PIXEL" and area and (area.offsetX ~= 0 or area.offsetY ~= 0) then
local coords = {}
for val in string.gmatch(tostring(gData), "([^\]+)") do
table.insert(coords, tonumber(val))
end
for idx = 1, #coords, 2 do
if coords[idx] and coords[idx + 1] then
coords[idx]     = string.format("%.2f", coords[idx] - area.offsetX)
coords[idx + 1] = string.format("%.2f", coords[idx + 1] - area.offsetY)
end
end
gObj.GraphicData = table.concat(coords, "\\")
end
end
end
end
end
end