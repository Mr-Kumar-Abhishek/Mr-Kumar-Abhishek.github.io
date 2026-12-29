(function (global) {
  'use strict';

  function isSafeUrl(url) {
    return typeof url === 'string' && /^(\/(?!\/)|https?:\/\/)/i.test(url.trim());
  }

  function renderResults(container, items, noResultsText) {
    container.textContent = '';
    if (!items.length) {
      var empty = document.createElement('li');
      empty.className = 'list-group-item text-muted';
      empty.textContent = noResultsText;
      container.appendChild(empty);
      return;
    }

    for (var i = 0; i < items.length; i += 1) {
      var item = items[i] || {};
      var li = document.createElement('li');
      li.className = 'list-group-item list-group-item-action flex-column align-items-start';

      var link = document.createElement('a');
      link.className = 'd-flex w-100 justify-content-between';
      link.href = isSafeUrl(item.url) ? item.url : '#';

      var h5 = document.createElement('h5');
      h5.className = 'mb-1';
      h5.textContent = String(item.title || 'Untitled');
      link.appendChild(h5);
      li.appendChild(link);

      var descText = item.discription || item.description || '';
      if (descText) {
        var smallWrap = document.createElement('small');
        var p = document.createElement('p');
        p.className = 'mb-1';
        p.textContent = String(descText);
        smallWrap.appendChild(p);
        li.appendChild(smallWrap);
      }

      if (item.date) {
        var meta = document.createElement('span');
        meta.className = 'post-meta';
        var dateSmall = document.createElement('small');
        dateSmall.textContent = String(item.date);
        meta.appendChild(dateSmall);
        li.appendChild(meta);
      }

      container.appendChild(li);
    }
  }

  global.SimpleJekyllSearch = function (options) {
    if (!options || !options.searchInput || !options.resultsContainer || !options.json) {
      throw new Error('SimpleJekyllSearch --- missing required options');
    }

    var input = options.searchInput;
    var container = options.resultsContainer;
    var limit = Number(options.limit) || 10;
    var noResultsText = String(options.noResultsText || 'No results found');
    var records = [];

    function runSearch(query) {
      var q = String(query || '').trim().toLowerCase();
      if (!q) {
        container.textContent = '';
        return;
      }
      var terms = q.split(/\s+/);
      var matches = [];
      for (var i = 0; i < records.length && matches.length < limit; i += 1) {
        var entry = records[i] || {};
        var haystack = [
          entry.title,
          entry.category,
          entry.tags,
          entry.discription,
          entry.description,
          entry.date,
        ]
          .join(' ')
          .toLowerCase();
        var ok = terms.every(function (term) {
          return haystack.indexOf(term) !== -1;
        });
        if (ok) matches.push(entry);
      }
      renderResults(container, matches, noResultsText);
    }

    function bind(data) {
      records = Array.isArray(data) ? data : [];
      input.addEventListener('input', function () {
        runSearch(input.value);
      });
      if (input.value && input.value.trim()) {
        runSearch(input.value);
      }
    }

    if (Array.isArray(options.json)) {
      bind(options.json);
    } else {
      fetch(String(options.json), { credentials: 'same-origin' })
        .then(function (resp) {
          if (!resp.ok) throw new Error('HTTP ' + resp.status);
          return resp.json();
        })
        .then(bind)
        .catch(function () {
          records = [];
        });
    }

    return { search: runSearch };
  };
})(window);
