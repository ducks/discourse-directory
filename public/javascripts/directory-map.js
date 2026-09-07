(function () {
  "use strict";

  function appendLink(parent, label, url, strong) {
    const link = document.createElement("a");
    link.href = url;
    link.textContent = label;
    if (strong) {
      const wrapper = document.createElement("strong");
      wrapper.append(link);
      parent.append(wrapper);
    } else {
      parent.append(link);
    }
  }

  function popupFor(pin) {
    const popup = document.createElement("div");
    appendLink(popup, pin.label, pin.url, true);

    if (pin.address) {
      const address = document.createElement("div");
      address.textContent = pin.address;
      popup.append(address);
    }

    if (pin.entries.length > 0) {
      const entries = document.createElement("div");
      pin.entries.forEach((entry, index) => {
        if (index > 0) {
          entries.append(document.createElement("br"));
        }
        appendLink(entries, entry.label, entry.url, false);
      });
      popup.append(entries);
    }

    return popup;
  }

  function initializeMap(element) {
    if (element.dataset.initialized || !window.L) {
      return;
    }

    const data = element.querySelector(".directory-map__data");
    const canvas = element.querySelector(".directory-map__canvas");
    const pins = JSON.parse(data.textContent);
    const map = window.L.map(canvas);
    const tileUrl = element.dataset.tileUrl;
    const attribution = element.dataset.attribution;

    window.L.tileLayer(tileUrl, { maxZoom: 19, attribution }).addTo(map);
    const bounds = [];
    pins.forEach((pin) => {
      const point = [pin.latitude, pin.longitude];
      window.L.marker(point).addTo(map).bindPopup(popupFor(pin));
      bounds.push(point);
    });

    if (bounds.length === 1) {
      map.setView(bounds[0], 15);
    } else {
      map.fitBounds(bounds, { padding: [40, 40] });
    }

    element.dataset.initialized = "true";
    element.directoryMap = map;
  }

  document.querySelectorAll("[data-directory-map]").forEach(initializeMap);
})();
