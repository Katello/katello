import React, { useEffect, useState } from 'react';
import PropTypes from 'prop-types';
import { useDispatch, useSelector, shallowEqual } from 'react-redux';
import { translate as __ } from 'foremanReact/common/I18n';
import { STATUS } from 'foremanReact/constants';
import { OutlinedBookmarkIcon } from '@patternfly/react-icons';
import {
  Dropdown,
  DropdownItem,
  DropdownList,
  MenuToggle,
  Divider,
} from '@patternfly/react-core';
import { getBookmarks } from './BookmarkActions';
import { selectBookmarks, selectBookmarkStatus } from './BookmarkSelectors';
import AddBookmarkModal from './AddBookmarkModal';

const Bookmark = ({
  selectItem, selectedItem, controller = '', isDisabled, readOnlyBookmarks,
}) => {
  const dispatch = useDispatch();
  const [dropdownOpen, setDropdownOpen] = useState(false);
  const [modalOpen, setModalOpen] = useState(false);
  const { results = [] } =
    useSelector(state => selectBookmarks(state, controller), shallowEqual);
  const status =
    useSelector(state => selectBookmarkStatus(state, controller), shallowEqual);
  const showActions = !readOnlyBookmarks;

  useEffect(() => {
    dispatch(getBookmarks(controller));
  }, [controller, dispatch]);

  const setSelectItem = (query) => {
    if (selectedItem !== query) {
      selectItem(query);
    }
    setDropdownOpen(false);
  };
  if (!results.length && readOnlyBookmarks) return null;

  const dropDownItems = [
    ...results.map(({ name, id, query }) => (
      <DropdownItem
        ouiaId={`bookmarkItem-${id}`}
        onClick={() => setSelectItem(query)}
        key={id}
        tooltip={query}
      >
        {name}
      </DropdownItem >)),
  ];
  if (showActions) {
    dropDownItems.push(
      <Divider component="li" key="separator" />,
      <DropdownItem
        ouiaId="add-bookmark"
        onClick={() => {
          setDropdownOpen(false);
          setModalOpen(true);
        }}
        key="ADD_BOOKMARK"
      >
        {selectedItem ? __('Bookmark this search') : __('Add new bookmark')}
      </DropdownItem >,
    );
  }


  return (
    <>
      <Dropdown
        containerOuiaId="bookmark-dropdown"
        aria-label="bookmark-dropdown"
        isOpen={dropdownOpen}
        onSelect={() => setDropdownOpen(false)}
        onOpenChange={setDropdownOpen}
        toggle={toggleRef => (
          <MenuToggle
            ref={toggleRef}
            ouiaId="bookmark-toggle"
            isDisabled={isDisabled || status !== STATUS.RESOLVED}
            id="toggle-id"
            onClick={() => setDropdownOpen(prev => !prev)}
            isExpanded={dropdownOpen}
            icon={<OutlinedBookmarkIcon />}
          />
        )}
      >
        <DropdownList>
          {dropDownItems}
        </DropdownList>
      </Dropdown>
      {modalOpen &&
        <AddBookmarkModal
          selectedItem={selectedItem}
          controller={controller}
          onClose={() => setModalOpen(false)}
        />}
    </>
  );
};

Bookmark.propTypes = {
  isDisabled: PropTypes.bool,
  controller: PropTypes.string.isRequired,
  selectItem: PropTypes.func.isRequired,
  selectedItem: PropTypes.string.isRequired,
  readOnlyBookmarks: PropTypes.bool,
};

Bookmark.defaultProps = {
  isDisabled: undefined,
  readOnlyBookmarks: false,
};

export default Bookmark;
