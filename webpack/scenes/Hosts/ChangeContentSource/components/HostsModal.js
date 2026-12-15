import React, { useState } from 'react';
import {
  Button,
  List,
  ListItem,
  SearchInput,
} from '@patternfly/react-core';
import {
  Modal,
  ModalVariant,
} from '@patternfly/react-core/deprecated';

import { translate as __ } from 'foremanReact/common/I18n';
import { foremanUrl } from 'foremanReact/common/helpers';

import PropTypes from 'prop-types';

const HostsModal = ({
  hosts, isOpen, setModalOpenState, modalTitle,
}) => {
  const [search, setSearch] = useState('');

  return (
    <Modal
      ouiaId="hosts-modal-modal"
      variant={ModalVariant.small}
      title={modalTitle}
      position="top"
      isOpen={isOpen}
      onClose={() => setModalOpenState(false)}
    >
      <SearchInput
        placeholder={__('Search')}
        value={search}
        onChange={(e, v) => setSearch(v)}
        onClear={() => setSearch('')}
      />
      <List isPlain isBordered className="margin-top-16">
        {(search ? hosts.filter(h => (`${h.name}`).includes(search)) : hosts).map(h => (
          <ListItem key={h.id}>
            <Button
              ouiaId={`hosts-modal-button-${h.id}`}
              component="a"
              href={foremanUrl(`/new/hosts/${h.name}`)}
              variant="link"
              target="_blank"
              isInline
            >
              {h.name}
            </Button>
          </ListItem>
        ))}
      </List>
    </Modal>);
};

HostsModal.propTypes = {
  hosts: PropTypes.arrayOf(PropTypes.shape({})).isRequired,
  isOpen: PropTypes.bool.isRequired,
  setModalOpenState: PropTypes.func.isRequired,
  modalTitle: PropTypes.string.isRequired,
};

export default HostsModal;
