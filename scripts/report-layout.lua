-- Keep the Word chapters on the same page boundaries as the PDF.
function Header(header)
  if FORMAT == "docx" and header.level == 2 then
    return {pandoc.RawBlock("openxml", '<w:p><w:r><w:br w:type="page"/></w:r></w:p>'), header}
  end
end

function Image(image)
  if FORMAT == "docx" then
    image.attributes.width = "5.7in"
    if image.src:match("term%-troubleshoot") then image.attributes.width = "4.5in" end
    if image.src:match("term%-verify") then image.attributes.width = "4.6in" end
  end
  return image
end
